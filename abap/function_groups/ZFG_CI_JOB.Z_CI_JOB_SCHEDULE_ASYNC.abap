*&---------------------------------------------------------------------*
*& Function group ZFG_CI_JOB / function module Z_CI_JOB_SCHEDULE_ASYNC
*&
*& STATUS: created and active in SAP, but NOT currently called by anything.
*&
*& It was built as a tRFC wrapper for the case where the RAP saver has to
*& hand job submission to a unit outside the RAP LUW (the original
*& BEHAVIOR_ILLEGAL_STATEMENT problem, caused by the SUBMIT statement in
*& ZCL_CI_JOB_SCHEDULER=>SCHEDULE).
*&
*& That problem was solved more simply instead: the scheduler now uses FM
*& JOB_SUBMIT rather than the SUBMIT statement, which is legal inside the
*& save sequence, so confirmSchedule schedules inline and no tRFC hop is
*& needed. This FM is kept for the deferred-execution option.
*&
*& NOTE: it is currently NOT remote-enabled (TFDIR-FMODE is blank), so
*& CALL FUNCTION ... IN BACKGROUND TASK would fail. Tick "Remote-Enabled
*& Module" in SE37 before using it that way.
*&---------------------------------------------------------------------*
FUNCTION z_ci_job_schedule_async
  IMPORTING
    VALUE(iv_token) TYPE sysuuid_x16.

  DATA(ls_result) = zcl_ci_job_scheduler=>schedule( iv_token = iv_token ).

  IF ls_result-success = abap_false.
    " schedule() already writes its own ZCI_JOB_AUD failure row and sets the
    " token status; nothing to roll back here. Keep the tRFC unit successful so
    " it is not retried endlessly against a token that is no longer CONFIRMED.
    RETURN.
  ENDIF.

ENDFUNCTION.
