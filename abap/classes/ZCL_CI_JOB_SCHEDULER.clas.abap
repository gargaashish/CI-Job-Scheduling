CLASS zcl_ci_job_scheduler DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.

    TYPES:
      BEGIN OF ty_execution_result,
        success      TYPE abap_bool,
        reason       TYPE string,
        request_id   TYPE zci_job_tok-request_id,
        sap_jobname  TYPE btcjob,
        sap_jobcount TYPE btcjobcnt,
      END OF ty_execution_result .

    CONSTANTS:
      " RFKK_MA_SCHEDULER's own selection screen carries only P_AKTYP/P_COPYD/P_COPYI
      " (see source) - no country, no date/time-of-run fields. Country is encoded
      " entirely in WHICH named variant is chosen (e.g. SG_PRINT_TEMP, MY_PRINT_TEMP);
      " the variant's P_COPYD/P_COPYI point at that country's own prior parameter run,
      " which is where country-specific selections actually live. "When" is controlled
      " purely by the background job's start time (JOB_CLOSE), not by any report field.
      c_default_program TYPE progname VALUE 'RFKK_MA_SCHEDULER' .

    CLASS-METHODS schedule
      IMPORTING
        !iv_token   TYPE sysuuid_x16
        !iv_program TYPE progname DEFAULT c_default_program
      RETURNING
        VALUE(rs_result) TYPE ty_execution_result .

ENDCLASS.



CLASS zcl_ci_job_scheduler IMPLEMENTATION.


  METHOD schedule.

    rs_result-success = abap_false.

    " 1. Load the confirmed token.
    DATA ls_tok TYPE zci_job_tok.
    SELECT SINGLE *
      FROM zci_job_tok
      WHERE token = @iv_token
      INTO @ls_tok.

    IF sy-subrc <> 0.
      rs_result-reason = 'TOKEN_NOT_FOUND'.
      RETURN.
    ENDIF.

    rs_result-request_id = ls_tok-request_id.

    IF ls_tok-status <> 'CONFIRMED'.
      rs_result-reason = |TOKEN_NOT_CONFIRMED_STATUS_{ ls_tok-status }|.
      RETURN.
    ENDIF.

    " 2. Atomically claim the token (CONFIRMED -> EXECUTING) so a retried/duplicate
    "    execute call for the same token cannot submit the job twice (NFR-3).
    UPDATE zci_job_tok SET status = 'EXECUTING'
      WHERE token = @iv_token AND status = 'CONFIRMED'.

    IF sy-subrc <> 0.
      rs_result-reason = 'TOKEN_ALREADY_CLAIMED'.
      RETURN.
    ENDIF.

    " 3. Defense-in-depth re-authorization at execution time.
    DATA(ls_variant) = zcl_ci_job_variant_repo=>get_variant(
                          iv_aktyp      = ls_tok-aktyp
                          iv_variant_kk = ls_tok-variant_kk ).

    DATA lv_now TYPE timestampl.
    GET TIME STAMP FIELD lv_now.

    DATA lv_actvt TYPE activ_auth.
    IF ls_tok-dry_run = 'X'.
      lv_actvt = '03'.
    ELSEIF ls_tok-schedule_ts IS NOT INITIAL AND ls_tok-schedule_ts > lv_now.
      lv_actvt = '02'.
    ELSE.
      lv_actvt = '01'.
    ENDIF.

    IF zcl_ci_job_variant_repo=>is_authorized( is_variant = ls_variant iv_actvt = lv_actvt ) = abap_false.
      UPDATE zci_job_tok SET status = 'REJECTED' WHERE token = @iv_token.
      zcl_ci_job_audit=>log(
        iv_request_id    = ls_tok-request_id
        iv_step          = 'EXECUTE'
        iv_aktyp         = ls_tok-aktyp
        iv_variant_kk    = ls_tok-variant_kk
        iv_result_status = 'AUTH_FAIL'
        iv_error_code    = 'NO_AUTH'
        iv_error_text    = 'User not authorized for this activity at execution time' ).
      rs_result-reason = 'NOT_AUTHORIZED'.
      RETURN.
    ENDIF.

    " 4. Resolve job start date/time from the confirmed schedule timestamp
    "    (initial/blank schedule_ts = run immediately).
    DATA lv_date TYPE d.
    DATA lv_time TYPE t.
    DATA lv_immediate TYPE abap_bool.
    IF ls_tok-schedule_ts IS INITIAL.
      lv_date      = sy-datum.
      lv_time      = sy-uzeit.
      lv_immediate = abap_true.
    ELSE.
      CONVERT TIME STAMP ls_tok-schedule_ts TIME ZONE sy-zonlo INTO DATE lv_date TIME lv_time.
      lv_immediate = abap_false.
    ENDIF.

    " 5. Open, submit, and close the background job. The named variant already
    "    encodes both the activity type (P_AKTYP) and the country (via which
    "    prior parameter run P_COPYD/P_COPYI points at) - nothing else to override.
    DATA lv_jobname  TYPE btcjob VALUE 'ZCI_JOB_SCHED'.
    DATA lv_jobcount TYPE btcjobcnt.

    CALL FUNCTION 'JOB_OPEN'
      EXPORTING
        jobname          = lv_jobname
      IMPORTING
        jobcount         = lv_jobcount
      EXCEPTIONS
        cant_create_job  = 1
        invalid_job_data = 2
        jobname_missing  = 3
        OTHERS           = 4.

    IF sy-subrc <> 0.
      UPDATE zci_job_tok SET status = 'FAILED' WHERE token = @iv_token.
      rs_result-reason = 'JOB_OPEN_FAILED'.
      zcl_ci_job_audit=>log(
        iv_request_id   = ls_tok-request_id
        iv_step         = 'EXECUTE'
        iv_aktyp        = ls_tok-aktyp
        iv_variant_kk   = ls_tok-variant_kk
        iv_result_status = 'FAILED'
        iv_error_code   = 'JOB_OPEN' ).
      RETURN.
    ENDIF.

    " Add the report step via FM JOB_SUBMIT rather than the ABAP SUBMIT statement:
    " SUBMIT is an illegal statement inside the RAP save sequence and raised
    " BEHAVIOR_ILLEGAL_STATEMENT when confirmSchedule triggered this method.
    " JOB_SUBMIT inserts exactly the same step (report + named variant) into the
    " already-open job, and is callable from any context. It also records the real
    " governed variant name on the job step, where SUBMIT stored an anonymous
    " snapshot variant (&0000000000001) - better for audit.
    DATA lv_report  TYPE btcprog.
    DATA lv_variant TYPE btcvariant.
    lv_report  = iv_program.
    lv_variant = ls_tok-variant_kk.

    CALL FUNCTION 'JOB_SUBMIT'
      EXPORTING
        authcknam               = sy-uname
        jobcount                = lv_jobcount
        jobname                 = lv_jobname
        report                  = lv_report
        variant                 = lv_variant
      EXCEPTIONS
        bad_priparams           = 1
        bad_xpgflags            = 2
        invalid_jobdata         = 3
        jobname_missing         = 4
        job_notex               = 5
        job_submit_failed       = 6
        lock_failed             = 7
        program_missing         = 8
        prog_abap_and_extpg_set = 9
        OTHERS                  = 10.

    IF sy-subrc <> 0.
      UPDATE zci_job_tok SET status = 'FAILED' WHERE token = @iv_token.
      rs_result-reason = |SUBMIT_FAILED_{ sy-subrc }|.
      zcl_ci_job_audit=>log(
        iv_request_id    = ls_tok-request_id
        iv_step          = 'EXECUTE'
        iv_aktyp         = ls_tok-aktyp
        iv_variant_kk    = ls_tok-variant_kk
        iv_result_status = 'FAILED'
        iv_error_code    = 'SUBMIT_ERR' ).
      RETURN.
    ENDIF.

    CALL FUNCTION 'JOB_CLOSE'
      EXPORTING
        jobcount             = lv_jobcount
        jobname               = lv_jobname
        sdlstrtdt             = lv_date
        sdlstrttm             = lv_time
        strtimmed             = lv_immediate
      EXCEPTIONS
        cant_start_immediate = 1
        invalid_startdate    = 2
        jobname_missing      = 3
        job_close_failed     = 4
        job_nosteps           = 5
        job_notex             = 6
        lock_failed           = 7
        invalid_target        = 8
        OTHERS                = 9.

    IF sy-subrc <> 0.
      UPDATE zci_job_tok SET status       = 'FAILED',
                              sap_jobname  = @lv_jobname,
                              sap_jobcount = @lv_jobcount
        WHERE token = @iv_token.
      rs_result-reason = 'JOB_CLOSE_FAILED'.
      zcl_ci_job_audit=>log(
        iv_request_id    = ls_tok-request_id
        iv_step          = 'EXECUTE'
        iv_aktyp         = ls_tok-aktyp
        iv_variant_kk    = ls_tok-variant_kk
        iv_result_status = 'FAILED'
        iv_error_code    = 'JOB_CLOSE'
        iv_sap_jobname   = lv_jobname
        iv_sap_jobcount  = lv_jobcount ).
      RETURN.
    ENDIF.

    UPDATE zci_job_tok SET status       = 'EXECUTED',
                            sap_jobname  = @lv_jobname,
                            sap_jobcount = @lv_jobcount
      WHERE token = @iv_token.

    rs_result-success      = abap_true.
    rs_result-reason       = 'OK'.
    rs_result-sap_jobname  = lv_jobname.
    rs_result-sap_jobcount = lv_jobcount.

    zcl_ci_job_audit=>log(
      iv_request_id    = ls_tok-request_id
      iv_step          = 'EXECUTE'
      iv_aktyp         = ls_tok-aktyp
      iv_variant_kk    = ls_tok-variant_kk
      iv_exec_mode     = 'DIRECT_JOB'
      iv_result_status = 'SCHEDULED'
      iv_sap_jobname   = lv_jobname
      iv_sap_jobcount  = lv_jobcount
      iv_schedule_ts   = ls_tok-schedule_ts
      iv_p_runref      = ls_tok-request_id ).

  ENDMETHOD.

ENDCLASS.
