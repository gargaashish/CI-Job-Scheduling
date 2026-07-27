*&---------------------------------------------------------------------*
*& Local Types / Implementations include (CCIMP) of ZBP_CI_JOB_VARIANT.
*& Pasted + activated in SAP on 2026-07-27 (transport S4HK903272).
*&---------------------------------------------------------------------*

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
