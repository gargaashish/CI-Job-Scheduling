*&---------------------------------------------------------------------*
*& Report ZCI_JOB_TEST_FLOW
*& Exercises recommend -> issue_token -> confirm -> replay-rejection
*& against the real seeded SG COPR variant. Deliberately does NOT call
*& ZCL_CI_JOB_SCHEDULER=>SCHEDULE - that would really submit a background
*& job for SG_PRINT_TEMP and trigger a live correspondence-print run.
*& Cleans up only the test token row it creates; leaves the seeded
*& variant row untouched.
*&---------------------------------------------------------------------*
REPORT zci_job_test_flow.

START-OF-SELECTION.

  DATA(ls_reco) = zcl_ci_job_recommender=>recommend(
                    iv_country = 'SG'
                    iv_aktyp   = 'COPR' ).

  IF ls_reco-blockers IS NOT INITIAL.
    LOOP AT ls_reco-blockers INTO DATA(lv_blocker).
      WRITE: / 'BLOCKER:', lv_blocker.
    ENDLOOP.
  ELSE.
    WRITE: / 'Recommended variant:', ls_reco-recommended-variant_kk.
    WRITE: / 'Explanation:', ls_reco-explanation.
  ENDIF.

  CHECK ls_reco-recommended-variant_kk IS NOT INITIAL.

  zcl_ci_job_audit=>log(
    iv_request_id   = 'TESTFLOW001'
    iv_step         = 'REQUEST'
    iv_aktyp        = 'COPR'
    iv_variant_kk   = ls_reco-recommended-variant_kk
    iv_request_text = 'TEST: run correspondence print for SG now' ).

  DATA lv_blank_ts TYPE timestampl.
  CLEAR lv_blank_ts.

  DATA(ls_token) = zcl_ci_job_confirmation=>issue_token(
                     iv_request_id   = 'TESTFLOW001'
                     iv_aktyp        = 'COPR'
                     iv_variant_kk   = ls_reco-recommended-variant_kk
                     iv_country_code = 'SG'
                     iv_schedule_ts  = lv_blank_ts
                     iv_exec_mode    = 'DIRECT_JOB' ).

  WRITE: / 'Token issued, status:', ls_token-status.

  DATA(ls_confirm) = zcl_ci_job_confirmation=>confirm( iv_token = ls_token-token ).
  WRITE: / 'Confirm #1 valid:', ls_confirm-valid, 'reason:', ls_confirm-reason.

  DATA(ls_confirm2) = zcl_ci_job_confirmation=>confirm( iv_token = ls_token-token ).
  WRITE: / 'Confirm #2 (replay, should be rejected) valid:', ls_confirm2-valid, 'reason:', ls_confirm2-reason.

  zcl_ci_job_audit=>log(
    iv_request_id     = 'TESTFLOW001'
    iv_step           = 'CONFIRM'
    iv_aktyp          = 'COPR'
    iv_variant_kk     = ls_reco-recommended-variant_kk
    iv_confirm_status = CONV #( ls_confirm-reason )
    iv_result_status  = COND #( WHEN ls_confirm-valid = abap_true THEN 'CONFIRMED' ELSE 'FAILED' ) ).

  DELETE FROM zci_job_tok WHERE token = ls_token-token.
  WRITE: / '---', / 'Cleaned up test token. Variant row and audit trail (request TESTFLOW001) left in place for inspection.'.
