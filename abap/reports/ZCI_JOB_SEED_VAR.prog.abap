*&---------------------------------------------------------------------*
*& Report ZCI_JOB_SEED_VAR
*& One-time (idempotent) seed of the real RFKK_MA_SCHEDULER variants
*& into ZCI_JOB_VAR. Safe to run more than once (MODIFY, not INSERT).
*&---------------------------------------------------------------------*
REPORT zci_job_seed_var.

DATA ls_var TYPE zci_job_var.

DEFINE seed_row.
  CLEAR ls_var.
  ls_var-mandt            = sy-mandt.
  ls_var-aktyp             = 'COPR'.
  ls_var-variant_kk        = &1.
  ls_var-display_name      = &2.
  ls_var-country_code      = &3.
  ls_var-purpose           = 'STANDARD'.
  ls_var-active_flag       = 'X'.
  ls_var-allow_immediate   = 'X'.
  ls_var-allow_future      = 'X'.
  ls_var-allow_simulation  = ''.
  ls_var-risk_level        = 'LOW'.
  ls_var-auth_group        = 'CI_PRINT'.
  ls_var-rank_weight       = 100.
  ls_var-description       = &4.
  ls_var-last_changed_by   = sy-uname.
  GET TIME STAMP FIELD ls_var-last_changed_at.
  MODIFY zci_job_var FROM ls_var.
  IF sy-subrc = 0.
    WRITE: / 'Seeded/updated:', ls_var-variant_kk, ls_var-country_code.
  ELSE.
    WRITE: / 'FAILED to seed:', ls_var-variant_kk.
  ENDIF.
END-OF-DEFINITION.

START-OF-SELECTION.

  seed_row 'MY_PRINT_TEMP'  'Malaysia Correspondence Print'
           'MY' 'Malaysia standard COPR variant (real, created 2026-07-25)'.

  seed_row 'PH_PRINT_TEMP'  'Philippines Correspondence Print'
           'PH' 'Philippines standard COPR variant (real, created 2026-07-25)'.

  seed_row 'SG_PRINT_TEMP'  'Singapore Correspondence Print'
           'SG' 'Singapore standard COPR variant (real, created 2026-07-25)'.

  seed_row 'SGCORP_PRNTTMP' 'Singapore Corporate Correspondence Print'
           'SG' 'Singapore corporate-entity COPR variant (real, created 2026-07-25) - company code distinguishing this from SG_PRINT_TEMP not yet confirmed'.

  WRITE: / '---', / 'Done. Verify with: SELECT * FROM zci_job_var.'.
