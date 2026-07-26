CLASS zcl_ci_job_variant_repo DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.

    TYPES:
      BEGIN OF ty_variant,
        aktyp            TYPE aktyp_kk,
        object_kk        TYPE object_kk,
        variant_kk       TYPE variant,
        display_name     TYPE zci_job_var-display_name,
        country_code     TYPE land1,
        company_code     TYPE bukrs,
        purpose          TYPE zci_job_var-purpose,
        active_flag      TYPE zci_job_var-active_flag,
        allow_immediate  TYPE zci_job_var-allow_immediate,
        allow_future     TYPE zci_job_var-allow_future,
        allow_simulation TYPE zci_job_var-allow_simulation,
        risk_level       TYPE zci_job_var-risk_level,
        auth_group       TYPE zci_job_var-auth_group,
        rank_weight      TYPE zci_job_var-rank_weight,
        description      TYPE zci_job_var-description,
      END OF ty_variant .
    TYPES:
      ty_variant_t TYPE STANDARD TABLE OF ty_variant WITH EMPTY KEY .

    TYPES:
      BEGIN OF ty_scheduler_variant,
        variant_kk   TYPE variant,
        country_code TYPE land1,
        created_by   TYPE syuname,
        created_on   TYPE d,
        vtext        TYPE rvart_vtxt,
      END OF ty_scheduler_variant .
    TYPES:
      ty_scheduler_variant_t TYPE STANDARD TABLE OF ty_scheduler_variant WITH EMPTY KEY .

    CLASS-METHODS get_eligible_variants
      IMPORTING
        !iv_country     TYPE land1 OPTIONAL
        !iv_aktyp       TYPE aktyp_kk OPTIONAL
        !iv_actvt       TYPE activ_auth DEFAULT '03'
        !iv_active_only TYPE abap_bool DEFAULT abap_true
      RETURNING
        VALUE(rt_variants) TYPE ty_variant_t .

    CLASS-METHODS is_authorized
      IMPORTING
        !is_variant       TYPE ty_variant
        !iv_actvt         TYPE activ_auth
      RETURNING
        VALUE(rv_authorized) TYPE abap_bool .

    CLASS-METHODS get_variant
      IMPORTING
        !iv_aktyp      TYPE aktyp_kk
        !iv_variant_kk TYPE variant
      RETURNING
        VALUE(rs_variant) TYPE ty_variant .

    CLASS-METHODS get_scheduler_variants
      IMPORTING
        !iv_program     TYPE progname DEFAULT 'RFKK_MA_SCHEDULER'
        !iv_country     TYPE land1 OPTIONAL
        !iv_name_filter TYPE string OPTIONAL
      RETURNING
        VALUE(rt_variants) TYPE ty_scheduler_variant_t .

    CLASS-METHODS derive_country_from_name
      IMPORTING
        !iv_variant_kk TYPE variant
      RETURNING
        VALUE(rv_country) TYPE land1 .

ENDCLASS.



CLASS zcl_ci_job_variant_repo IMPLEMENTATION.


  METHOD get_eligible_variants.

    DATA lt_all TYPE ty_variant_t.

    SELECT aktyp, object_kk, variant_kk, display_name, country_code, company_code,
           purpose, active_flag, allow_immediate, allow_future, allow_simulation,
           risk_level, auth_group, rank_weight, description
      FROM zci_job_var
      WHERE ( aktyp = @iv_aktyp OR @iv_aktyp IS INITIAL )
        AND ( country_code = @iv_country OR @iv_country IS INITIAL )
        AND ( active_flag = 'X' OR @iv_active_only = @abap_false )
      INTO TABLE @lt_all.

    " Cross-check each governed row against what actually exists live in
    " RFKK_MA_SCHEDULER right now (via RS_VARIANT_ADMIN_DATA) - a registry
    " row whose variant has been deleted or renamed in SAP must never be
    " treated as eligible.
    DATA(lt_live) = get_scheduler_variants( iv_country = iv_country ).

    LOOP AT lt_all INTO DATA(ls_variant).
      READ TABLE lt_live TRANSPORTING NO FIELDS WITH KEY variant_kk = ls_variant-variant_kk.
      IF sy-subrc <> 0.
        CONTINUE.
      ENDIF.

      IF is_authorized( is_variant = ls_variant iv_actvt = iv_actvt ) = abap_true.
        APPEND ls_variant TO rt_variants.
      ENDIF.
    ENDLOOP.

  ENDMETHOD.


  METHOD is_authorized.

    " NOTE: authorization object Z_CI_JOB (fields ACTVT/COUNTRY/AKTYP/RISKLVL) must be
    " created via SU21/PFCG - outside ADT object types available to this build.
    " AUTHORITY-CHECK fails safe (sy-subrc <> 0) if the object is not yet configured.
    AUTHORITY-CHECK OBJECT 'Z_CI_JOB'
      ID 'ACTVT'   FIELD iv_actvt
      ID 'COUNTRY' FIELD is_variant-country_code
      ID 'AKTYP'   FIELD is_variant-aktyp
      ID 'RISKLVL' FIELD is_variant-risk_level.

    rv_authorized = xsdbool( sy-subrc = 0 ).

  ENDMETHOD.


  METHOD get_variant.

    SELECT SINGLE aktyp, object_kk, variant_kk, display_name, country_code, company_code,
           purpose, active_flag, allow_immediate, allow_future, allow_simulation,
           risk_level, auth_group, rank_weight, description
      FROM zci_job_var
      WHERE aktyp = @iv_aktyp
        AND variant_kk = @iv_variant_kk
      INTO CORRESPONDING FIELDS OF @rs_variant.

  ENDMETHOD.


  METHOD get_scheduler_variants.

    " RS_VARIANT_ADMIN_DATA (function group SVAR) is the supported SAP API for
    " listing a program's real variants - it joins VARID with VARIT (variant
    " description text) so we get VTEXT for free, instead of re-reading VARID
    " directly and guessing at descriptions ourselves.
    DATA lt_variant_info  TYPE STANDARD TABLE OF rsvaradmin.
    DATA lt_variant_names TYPE STANDARD TABLE OF rsvarrange.

    CALL FUNCTION 'RS_VARIANT_ADMIN_DATA'
      EXPORTING
        curr_report   = iv_program
      TABLES
        variant_info  = lt_variant_info
        variant_names = lt_variant_names
      EXCEPTIONS
        no_variants   = 1
        OTHERS        = 2.

    IF sy-subrc <> 0.
      RETURN.
    ENDIF.

    LOOP AT lt_variant_info INTO DATA(ls_info).

      IF iv_name_filter IS NOT INITIAL AND ls_info-variant NS iv_name_filter.
        CONTINUE.
      ENDIF.

      DATA(lv_country) = derive_country_from_name( ls_info-variant ).

      IF iv_country IS NOT INITIAL AND lv_country <> iv_country.
        CONTINUE.
      ENDIF.

      APPEND VALUE #( variant_kk   = ls_info-variant
                       country_code = lv_country
                       created_by   = ls_info-ename
                       created_on   = ls_info-edat
                       vtext        = ls_info-vtext ) TO rt_variants.

    ENDLOOP.

  ENDMETHOD.


  METHOD derive_country_from_name.

    " Country is encoded in the variant name itself (confirmed against real
    " variants: SG_PRINT_TEMP, MY_PRINT_TEMP, PH_PRINT_TEMP, SGCORP_PRNTTMP).
    " Rule: the first 2 characters, validated against the real SAP country
    " table T005 - this handles both plain prefixes (SG_..., MY_...) and
    " entity-qualified ones (SGCORP... still starts with the valid code SG)
    " without needing a hardcoded country list or an underscore-split guess.
    DATA(lv_candidate) = iv_variant_kk(2).

    SELECT SINGLE land1
      FROM t005
      INTO @rv_country
      WHERE land1 = @lv_candidate.

    IF sy-subrc <> 0.
      CLEAR rv_country.
    ENDIF.

  ENDMETHOD.

ENDCLASS.
