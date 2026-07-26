CLASS zcl_ci_job_audit DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.

    TYPES:
      ty_audit_t TYPE STANDARD TABLE OF zci_job_aud WITH EMPTY KEY .

    CLASS-METHODS log
      IMPORTING
        !iv_request_id     TYPE zci_job_aud-request_id
        !iv_step           TYPE zci_job_aud-step
        !iv_user_id        TYPE syuname OPTIONAL
        !iv_aktyp          TYPE aktyp_kk OPTIONAL
        !iv_variant_kk     TYPE variant OPTIONAL
        !iv_request_text   TYPE zci_job_aud-request_text OPTIONAL
        !iv_intent_json    TYPE string OPTIONAL
        !iv_recommend_json TYPE string OPTIONAL
        !iv_confirm_status TYPE zci_job_aud-confirm_status OPTIONAL
        !iv_schedule_ts    TYPE timestampl OPTIONAL
        !iv_exec_mode      TYPE zci_job_aud-exec_mode OPTIONAL
        !iv_result_status  TYPE zci_job_aud-result_status OPTIONAL
        !iv_sap_jobname    TYPE btcjob OPTIONAL
        !iv_sap_jobcount   TYPE btcjobcnt OPTIONAL
        !iv_p_runref       TYPE zci_job_aud-p_runref OPTIONAL
        !iv_error_code     TYPE zci_job_aud-error_code OPTIONAL
        !iv_error_text     TYPE zci_job_aud-error_text OPTIONAL
      RETURNING
        VALUE(rv_audit_id) TYPE sysuuid_x16 .

    CLASS-METHODS get_history
      IMPORTING
        !iv_request_id TYPE zci_job_aud-request_id
      RETURNING
        VALUE(rt_rows) TYPE ty_audit_t .

ENDCLASS.



CLASS zcl_ci_job_audit IMPLEMENTATION.


  METHOD log.

    DATA ls_aud TYPE zci_job_aud.

    TRY.
        ls_aud-audit_id = cl_system_uuid=>create_uuid_x16_static( ).
      CATCH cx_uuid_error.
        RETURN.
    ENDTRY.

    ls_aud-mandt          = sy-mandt.
    ls_aud-request_id     = iv_request_id.
    ls_aud-step           = iv_step.
    ls_aud-user_id        = COND #( WHEN iv_user_id IS NOT INITIAL THEN iv_user_id ELSE sy-uname ).
    ls_aud-aktyp          = iv_aktyp.
    ls_aud-variant_kk     = iv_variant_kk.
    ls_aud-request_text   = iv_request_text.
    ls_aud-intent_json    = iv_intent_json.
    ls_aud-recommend_json = iv_recommend_json.
    ls_aud-confirm_status = iv_confirm_status.
    ls_aud-schedule_ts    = iv_schedule_ts.
    ls_aud-exec_mode      = iv_exec_mode.
    ls_aud-result_status  = iv_result_status.
    ls_aud-sap_jobname    = iv_sap_jobname.
    ls_aud-sap_jobcount   = iv_sap_jobcount.
    ls_aud-p_runref       = iv_p_runref.
    ls_aud-error_code     = iv_error_code.
    ls_aud-error_text     = iv_error_text.

    GET TIME STAMP FIELD ls_aud-created_at.

    INSERT zci_job_aud FROM ls_aud.
    IF sy-subrc = 0.
      rv_audit_id = ls_aud-audit_id.
    ENDIF.

  ENDMETHOD.


  METHOD get_history.

    SELECT *
      FROM zci_job_aud
      WHERE request_id = @iv_request_id
      ORDER BY created_at
      INTO TABLE @rt_rows.

  ENDMETHOD.

ENDCLASS.
