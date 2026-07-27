*&---------------------------------------------------------------------*
*& Report ZCI_JOB_DISPATCH
*& Submits the background job for every CONFIRMED CI job request.
*&
*& Not on the critical path any more: since ZCL_CI_JOB_SCHEDULER switched
*& from the SUBMIT statement to FM JOB_SUBMIT, confirmSchedule schedules the
*& job inline and requests normally reach EXECUTED without this report.
*&
*& It is kept as the operational safety net:
*&   - recovers tokens stranded in EXECUTING with no job name (that state can
*&     only come from an aborted submission, never a successful one, so they
*&     are safe to retry)
*&   - dispatches anything left CONFIRMED if an inline submission ever fails
*&   - p_test lists what would be dispatched without submitting
*&
*& Schedule it periodically (every few minutes is plenty) or run on demand.
*&---------------------------------------------------------------------*
REPORT zci_job_dispatch.

PARAMETERS p_recov AS CHECKBOX DEFAULT 'X'.  " reset stranded EXECUTING tokens
PARAMETERS p_test  AS CHECKBOX DEFAULT ' '.  " list only, do not submit

START-OF-SELECTION.

  DATA lt_tok TYPE STANDARD TABLE OF zci_job_tok.

  IF p_recov = 'X'.
    SELECT * FROM zci_job_tok INTO TABLE @lt_tok
      WHERE status = 'EXECUTING' AND sap_jobname = @space.
    LOOP AT lt_tok ASSIGNING FIELD-SYMBOL(<stranded>).
      UPDATE zci_job_tok SET status = 'CONFIRMED'
        WHERE token = @<stranded>-token AND status = 'EXECUTING' AND sap_jobname = @space.
      IF sy-subrc = 0.
        WRITE: / 'Recovered stranded request', <stranded>-request_id, '-> CONFIRMED'.
      ENDIF.
    ENDLOOP.
    IF lt_tok IS NOT INITIAL.
      COMMIT WORK AND WAIT.
    ENDIF.
  ENDIF.

  CLEAR lt_tok.
  SELECT * FROM zci_job_tok INTO TABLE @lt_tok
    WHERE status = 'CONFIRMED'
    ORDER BY issued_at ASCENDING.

  IF lt_tok IS INITIAL.
    WRITE: / 'No CONFIRMED requests to dispatch.'.
    RETURN.
  ENDIF.

  WRITE: / 'CONFIRMED requests found:', lines( lt_tok ).

  LOOP AT lt_tok ASSIGNING FIELD-SYMBOL(<tok>).

    IF p_test = 'X'.
      WRITE: / '(test)', <tok>-request_id, <tok>-variant_kk, <tok>-country_code.
      CONTINUE.
    ENDIF.

    DATA(ls_res) = zcl_ci_job_scheduler=>schedule( iv_token = <tok>-token ).

    IF ls_res-success = abap_true.
      WRITE: / 'Scheduled', <tok>-request_id, <tok>-variant_kk,
               '-> job', ls_res-sap_jobname, ls_res-sap_jobcount.
    ELSE.
      WRITE: / 'FAILED', <tok>-request_id, <tok>-variant_kk, '-> reason', ls_res-reason.
    ENDIF.

  ENDLOOP.

  COMMIT WORK AND WAIT.
  WRITE: / '---', / 'Done.'.
