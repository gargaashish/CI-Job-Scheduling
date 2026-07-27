# Manual steps needed to finish the RAP/OData build

> **✅ ALL THREE STEPS COMPLETED 2026-07-27 — no manual work remains.**
> The `abap_set_class_include` tool was fixed, and the service binding turned out to be
> creatable via a raw ADT API POST (`/sap/bc/adt/businessservices/bindings`), so none of
> this needed Eclipse in the end. What was done, all on transport `S4HK903272`
> (task `S4HK903275` for the service user):
>
> - Step 1: `lhc_variant` pasted into `ZBP_CI_JOB_VARIANT` CCIMP, activated clean.
> - Step 2: `lcl_buffer`/`lhc_request`/`lsc_request` pasted into `ZBP_CI_JOB_REQUEST` CCIMP, activated clean.
> - Step 3: binding `ZCI_JOB_SCHED_UI` (OData V4, service definition `ZCI_JOB_SCHED_SRVD`)
>   created, activated, and published (`published locally` via the odatav4 publishjobs endpoint).
>
> Live service URL: `/sap/opu/odata4/sap/zci_job_sched_ui/srvd/sap/zci_job_sched_srvd/0001/`
> — verified: `Variants/$count` returns 4; `$metadata` exposes `Variants`, `Requests`,
> and the bound actions `recommend` + `confirmSchedule`.
>
> The original instructions are kept below for reference.

Everything else (tables, classes, both CDS interface views, both BDEFs, both projection
views+BDEFs, the service definition `ZCI_JOB_SCHED_SRVD`) is already built and active.
Three things need to be done by hand in Eclipse ADT because the underlying tools can't
reach them:

---

## Step 1 — Paste into `ZBP_CI_JOB_VARIANT`

Open class `ZBP_CI_JOB_VARIANT` → the "Local Types" tab (or the class outline's
Definitions/Implementations section) → paste this in, save, activate:

```abap
CLASS lhc_variant DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR Variant RESULT result.
    METHODS read FOR READ
      IMPORTING keys FOR READ Variant RESULT result.
    METHODS lock FOR LOCK
      IMPORTING keys FOR LOCK Variant.
ENDCLASS.

CLASS lhc_variant IMPLEMENTATION.

  METHOD get_global_authorizations.
  ENDMETHOD.

  METHOD read.
    SELECT * FROM zi_ci_job_variant
      FOR ALL ENTRIES IN @keys
      WHERE Aktyp = @keys-Aktyp AND VariantKk = @keys-VariantKk
      INTO TABLE @DATA(lt_variants).

    LOOP AT lt_variants ASSIGNING FIELD-SYMBOL(<v>).
      APPEND CORRESPONDING #( <v> ) TO result.
    ENDLOOP.
  ENDMETHOD.

  METHOD lock.
  ENDMETHOD.

ENDCLASS.
```

---

## Step 2 — Paste into `ZBP_CI_JOB_REQUEST`

Same place, in class `ZBP_CI_JOB_REQUEST`:

```abap
CLASS lcl_buffer DEFINITION.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_recommend_intent,
             cid          TYPE string,
             token        TYPE sysuuid_x16,
             request_id   TYPE zci_job_tok-request_id,
             aktyp        TYPE aktyp_kk,
             variant_kk   TYPE variant,
             country_code TYPE land1,
             schedule_ts  TYPE timestampl,
             exec_mode    TYPE zci_job_tok-exec_mode,
             dry_run      TYPE abap_bool,
           END OF ty_recommend_intent.
    TYPES: BEGIN OF ty_confirm_intent,
             token     TYPE sysuuid_x16,
             confirmed TYPE abap_bool,
           END OF ty_confirm_intent.
    CLASS-DATA gt_recommend TYPE STANDARD TABLE OF ty_recommend_intent WITH EMPTY KEY.
    CLASS-DATA gt_confirm   TYPE STANDARD TABLE OF ty_confirm_intent WITH EMPTY KEY.
ENDCLASS.

CLASS lcl_buffer IMPLEMENTATION.
ENDCLASS.


CLASS lhc_request DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR Request RESULT result.
    METHODS read FOR READ
      IMPORTING keys FOR READ Request RESULT result.
    METHODS lock FOR LOCK
      IMPORTING keys FOR LOCK Request.
    METHODS recommend FOR MODIFY
      IMPORTING keys FOR ACTION Request~recommend RESULT result.
    METHODS confirmschedule FOR MODIFY
      IMPORTING keys FOR ACTION Request~confirmSchedule RESULT result.
ENDCLASS.

CLASS lhc_request IMPLEMENTATION.

  METHOD get_global_authorizations.
  ENDMETHOD.

  METHOD read.
    SELECT * FROM zi_ci_job_request
      FOR ALL ENTRIES IN @keys
      WHERE Token = @keys-Token
      INTO TABLE @DATA(lt_requests).

    LOOP AT lt_requests ASSIGNING FIELD-SYMBOL(<r>).
      APPEND CORRESPONDING #( <r> ) TO result.
    ENDLOOP.
  ENDMETHOD.

  METHOD lock.
  ENDMETHOD.

  METHOD recommend.
    LOOP AT keys ASSIGNING FIELD-SYMBOL(<k>).

      DATA lv_token TYPE sysuuid_x16.
      TRY.
          lv_token = cl_system_uuid=>create_uuid_x16_static( ).
        CATCH cx_uuid_error.
          CONTINUE.
      ENDTRY.

      DATA(ls_reco) = zcl_ci_job_recommender=>recommend(
                        iv_country = CONV #( <k>-%param-country_code )
                        iv_aktyp   = CONV #( <k>-%param-aktyp )
                        iv_purpose = CONV #( <k>-%param-purpose ) ).

      DATA ls_out TYPE zci_a_recommend_result.
      CLEAR ls_out.

      IF ls_reco-blockers IS NOT INITIAL.
        ls_out-status     = 'NO_MATCH'.
        ls_out-error_code = 'NO_MATCH'.
        LOOP AT ls_reco-blockers INTO DATA(lv_blocker).
          ls_out-error_message = |{ ls_out-error_message }{ lv_blocker } |.
        ENDLOOP.
        APPEND VALUE #( %cid = <k>-%cid %param = ls_out ) TO result.
        CONTINUE.
      ENDIF.

      DATA lv_schedule_ts TYPE timestampl.
      CLEAR lv_schedule_ts.
      IF <k>-%param-exec_mode = 'SCHEDULED' AND <k>-%param-schedule_date IS NOT INITIAL.
        CONVERT DATE <k>-%param-schedule_date
                TIME <k>-%param-schedule_time
                INTO TIME STAMP lv_schedule_ts TIME ZONE sy-zonlo.
      ENDIF.

      DATA lv_request_id TYPE zci_job_tok-request_id.
      lv_request_id = |REQ{ sy-datum }{ sy-uzeit }|.

      APPEND VALUE #( cid          = <k>-%cid
                       token        = lv_token
                       request_id   = lv_request_id
                       aktyp        = CONV #( <k>-%param-aktyp )
                       variant_kk   = ls_reco-recommended-variant_kk
                       country_code = CONV #( <k>-%param-country_code )
                       schedule_ts  = lv_schedule_ts
                       exec_mode    = CONV #( <k>-%param-exec_mode )
                       dry_run      = <k>-%param-dry_run )
             TO lcl_buffer=>gt_recommend.

      ls_out-token                = lv_token.
      ls_out-request_id           = lv_request_id.
      ls_out-aktyp                = ls_reco-recommended-aktyp.
      ls_out-variant_kk           = ls_reco-recommended-variant_kk.
      ls_out-display_name         = ls_reco-recommended-display_name.
      ls_out-country_code         = ls_reco-recommended-country_code.
      ls_out-explanation          = ls_reco-explanation.
      LOOP AT ls_reco-alternatives INTO DATA(ls_alt).
        ls_out-alternatives = |{ ls_out-alternatives }{ ls_alt-variant_kk } |.
      ENDLOOP.
      ls_out-resolved_schedule_ts = lv_schedule_ts.
      ls_out-status               = 'ISSUED'.

      APPEND VALUE #( %cid = <k>-%cid %param = ls_out ) TO result.
    ENDLOOP.
  ENDMETHOD.

  METHOD confirmschedule.
    LOOP AT keys ASSIGNING FIELD-SYMBOL(<k>).

      DATA ls_out TYPE zci_a_confirm_result.
      CLEAR ls_out.

      SELECT SINGLE status FROM zci_job_tok
        WHERE token = @<k>-%tky-Token
        INTO @DATA(lv_current_status).

      IF sy-subrc <> 0.
        ls_out-accepted = abap_false.
        ls_out-reason   = 'TOKEN_NOT_FOUND'.
        APPEND VALUE #( %tky = <k>-%tky %param = ls_out ) TO result.
        CONTINUE.
      ENDIF.

      IF lv_current_status <> 'ISSUED'.
        ls_out-accepted = abap_false.
        ls_out-status   = lv_current_status.
        ls_out-reason   = |ALREADY_{ lv_current_status }|.
        APPEND VALUE #( %tky = <k>-%tky %param = ls_out ) TO result.
        CONTINUE.
      ENDIF.

      IF <k>-%param-confirmed <> abap_true.
        ls_out-accepted = abap_false.
        ls_out-reason   = 'NOT_CONFIRMED'.
        APPEND VALUE #( %tky = <k>-%tky %param = ls_out ) TO result.
        CONTINUE.
      ENDIF.

      APPEND VALUE #( token = <k>-%tky-Token confirmed = abap_true ) TO lcl_buffer=>gt_confirm.

      ls_out-accepted = abap_true.
      ls_out-status   = 'ACCEPTED'.
      ls_out-reason   = 'QUEUED'.
      APPEND VALUE #( %tky = <k>-%tky %param = ls_out ) TO result.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.


CLASS lsc_request DEFINITION INHERITING FROM cl_abap_behavior_saver.
  PROTECTED SECTION.
    METHODS save REDEFINITION.
    METHODS cleanup_finalize REDEFINITION.
ENDCLASS.

CLASS lsc_request IMPLEMENTATION.

  METHOD save.
    LOOP AT lcl_buffer=>gt_recommend ASSIGNING FIELD-SYMBOL(<rec>).
      zcl_ci_job_confirmation=>issue_token(
        iv_token        = <rec>-token
        iv_request_id   = <rec>-request_id
        iv_aktyp        = <rec>-aktyp
        iv_variant_kk   = <rec>-variant_kk
        iv_country_code = <rec>-country_code
        iv_schedule_ts  = <rec>-schedule_ts
        iv_exec_mode    = <rec>-exec_mode
        iv_dry_run      = <rec>-dry_run ).
    ENDLOOP.

    LOOP AT lcl_buffer=>gt_confirm ASSIGNING FIELD-SYMBOL(<conf>).
      IF <conf>-confirmed = abap_true.
        DATA(ls_confirm) = zcl_ci_job_confirmation=>confirm( iv_token = <conf>-token ).
        IF ls_confirm-valid = abap_true.
          zcl_ci_job_scheduler=>schedule( iv_token = <conf>-token ).
        ENDIF.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD cleanup_finalize.
    CLEAR: lcl_buffer=>gt_recommend, lcl_buffer=>gt_confirm.
  ENDMETHOD.

ENDCLASS.
```

**Note on `confirmSchedule`'s response:** it reports `ACCEPTED`/`QUEUED` immediately
(interaction phase) — the *real* job name/count only lands after SAVE runs
`zcl_ci_job_scheduler=>schedule()`. A client should follow up with
`GET /Requests(<token>)` to see the final `Status`/`SapJobname`/`SapJobcount`. This
mirrors the same "accept now, real outcome on next read" pattern already used by the
proven `ZBP_CM_CASE` example in this system — not a shortcut I invented.

---

## Step 3 — Create the Service Binding

New → Other ABAP Repository Object → Service Binding, in package `ZFICA_IF`:

- Name: `ZCI_JOB_SCHED_UI`
- Description: CI Job Scheduling - OData V4 Service Binding
- Binding Type: **ODATA V4 - UI**
- Service Definition: `ZCI_JOB_SCHED_SRVD`

Save and activate. Once it exists, tell me — I can take it from there (I have a tool
that publishes an *existing* binding and reads back its service URL/entity sets; I
just can't create the binding object itself).

---

## After all three steps

Let me know and I'll:
1. Run `abap_syntax_check` on both behavior pool classes to confirm your pasted code compiles cleanly against the BDEFs.
2. Publish the service binding and pull back the live OData service URL.
3. Point the frontend prototype at the real service instead of its simulated logic.
