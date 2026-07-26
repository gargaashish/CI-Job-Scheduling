*&---------------------------------------------------------------------*
*& PENDING - not yet pasted/activated in the SAP system as of this
*& export. abap_set_class_include (the tool needed to write local
*& class includes) is currently broken in this session with a
*& "stateful mode" error - see docs/manual_rap_steps.md. This file is
*& what needs to be pasted into ZBP_CI_JOB_VARIANT's Local Types /
*& Implementations include (SE24: "Local Types" button > Implementations
*& tab; Eclipse ADT: class outline > Local Types).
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
