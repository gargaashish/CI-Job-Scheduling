CLASS zcl_ci_job_confirmation DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.

    TYPES:
      BEGIN OF ty_confirm_result,
        valid      TYPE abap_bool,
        reason     TYPE string,
        token_data TYPE zci_job_tok,
      END OF ty_confirm_result .

    CLASS-METHODS issue_token
      IMPORTING
        !iv_request_id       TYPE zci_job_tok-request_id
        !iv_user_id          TYPE syuname OPTIONAL
        !iv_aktyp            TYPE aktyp_kk
        !iv_variant_kk       TYPE variant
        !iv_country_code     TYPE land1
        !iv_schedule_ts      TYPE timestampl
        !iv_exec_mode        TYPE zci_job_tok-exec_mode
        !iv_dry_run          TYPE abap_bool DEFAULT abap_false
        !iv_validity_minutes TYPE i DEFAULT 15
        !iv_token            TYPE sysuuid_x16 OPTIONAL
      RETURNING
        VALUE(rs_token) TYPE zci_job_tok .

    CLASS-METHODS confirm
      IMPORTING
        !iv_token   TYPE sysuuid_x16
        !iv_user_id TYPE syuname OPTIONAL
      RETURNING
        VALUE(rs_result) TYPE ty_confirm_result .

ENDCLASS.



CLASS zcl_ci_job_confirmation IMPLEMENTATION.


  METHOD issue_token.

    DATA ls_tok TYPE zci_job_tok.

    IF iv_token IS NOT INITIAL.
      ls_tok-token = iv_token.
    ELSE.
      TRY.
          ls_tok-token = cl_system_uuid=>create_uuid_x16_static( ).
        CATCH cx_uuid_error.
          RETURN.
      ENDTRY.
    ENDIF.

    ls_tok-mandt        = sy-mandt.
    ls_tok-request_id   = iv_request_id.
    ls_tok-user_id      = COND #( WHEN iv_user_id IS NOT INITIAL THEN iv_user_id ELSE sy-uname ).
    ls_tok-aktyp        = iv_aktyp.
    ls_tok-variant_kk   = iv_variant_kk.
    ls_tok-country_code = iv_country_code.
    ls_tok-schedule_ts  = iv_schedule_ts.
    ls_tok-exec_mode    = iv_exec_mode.
    ls_tok-dry_run      = COND #( WHEN iv_dry_run = abap_true THEN 'X' ELSE space ).
    ls_tok-status       = 'ISSUED'.

    GET TIME STAMP FIELD ls_tok-issued_at.

    TRY.
        ls_tok-expires_at = cl_abap_tstmp=>add( tstmp = ls_tok-issued_at
                                                 secs  = iv_validity_minutes * 60 ).
      CATCH cx_parameter_invalid_range cx_parameter_invalid_type.
        ls_tok-expires_at = ls_tok-issued_at.
    ENDTRY.

    INSERT zci_job_tok FROM ls_tok.
    IF sy-subrc = 0.
      rs_token = ls_tok.
    ENDIF.

  ENDMETHOD.


  METHOD confirm.

    " NOTE: production hardening should wrap the read-check-update below in an
    " ENQUEUE/DEQUEUE lock on ZCI_JOB_TOK to close the race between two concurrent
    " confirm() calls for the same token. Not generated here - lock objects are not
    " among the ADT object types this build has create access to.

    DATA ls_tok TYPE zci_job_tok.

    SELECT SINGLE *
      FROM zci_job_tok
      WHERE token = @iv_token
      INTO @ls_tok.

    IF sy-subrc <> 0.
      rs_result-valid  = abap_false.
      rs_result-reason = 'TOKEN_NOT_FOUND'.
      RETURN.
    ENDIF.

    IF ls_tok-status <> 'ISSUED'.
      rs_result-valid      = abap_false.
      rs_result-reason     = |TOKEN_ALREADY_{ ls_tok-status }|.
      rs_result-token_data = ls_tok.
      RETURN.
    ENDIF.

    DATA lv_now TYPE timestampl.
    GET TIME STAMP FIELD lv_now.

    IF ls_tok-expires_at < lv_now.
      UPDATE zci_job_tok SET status = 'EXPIRED'
        WHERE token = @iv_token.
      ls_tok-status        = 'EXPIRED'.
      rs_result-valid      = abap_false.
      rs_result-reason     = 'TOKEN_EXPIRED'.
      rs_result-token_data = ls_tok.
      RETURN.
    ENDIF.

    UPDATE zci_job_tok SET status = 'CONFIRMED'
      WHERE token = @iv_token.

    ls_tok-status        = 'CONFIRMED'.
    rs_result-valid      = abap_true.
    rs_result-reason     = 'OK'.
    rs_result-token_data = ls_tok.

  ENDMETHOD.

ENDCLASS.
