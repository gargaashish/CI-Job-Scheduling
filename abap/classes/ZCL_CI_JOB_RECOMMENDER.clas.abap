CLASS zcl_ci_job_recommender DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.

    TYPES:
      ty_string_t TYPE STANDARD TABLE OF string WITH EMPTY KEY .
    TYPES:
      BEGIN OF ty_recommendation,
        recommended  TYPE zcl_ci_job_variant_repo=>ty_variant,
        alternatives TYPE zcl_ci_job_variant_repo=>ty_variant_t,
        explanation  TYPE string,
        blockers     TYPE ty_string_t,
      END OF ty_recommendation .

    CLASS-METHODS recommend
      IMPORTING
        !iv_country TYPE land1
        !iv_aktyp   TYPE aktyp_kk
        !iv_purpose TYPE zci_job_var-purpose OPTIONAL
      RETURNING
        VALUE(rs_result) TYPE ty_recommendation .

  PRIVATE SECTION.

    CLASS-METHODS pick_most_recently_run
      IMPORTING
        !it_candidates TYPE zcl_ci_job_variant_repo=>ty_variant_t
      RETURNING
        VALUE(rs_variant) TYPE zcl_ci_job_variant_repo=>ty_variant .

    CLASS-METHODS build_explanation
      IMPORTING
        !is_variant          TYPE zcl_ci_job_variant_repo=>ty_variant
        !iv_purpose_requested TYPE zci_job_var-purpose
        !iv_ambiguous        TYPE abap_bool
      RETURNING
        VALUE(rv_explanation) TYPE string .

ENDCLASS.



CLASS zcl_ci_job_recommender IMPLEMENTATION.


  METHOD recommend.

    DATA(lv_purpose) = COND zci_job_var-purpose( WHEN iv_purpose IS INITIAL THEN 'STANDARD' ELSE iv_purpose ).

    DATA(lt_candidates) = zcl_ci_job_variant_repo=>get_eligible_variants(
                             iv_country = iv_country
                             iv_aktyp   = iv_aktyp
                             iv_actvt   = '01' ).

    IF lt_candidates IS INITIAL.
      APPEND |No active, authorized variant found for AKTYP { iv_aktyp } / country { iv_country }.| TO rs_result-blockers.
      RETURN.
    ENDIF.

    DATA lt_purpose_match TYPE zcl_ci_job_variant_repo=>ty_variant_t.
    LOOP AT lt_candidates INTO DATA(ls_cand_pm) WHERE purpose = lv_purpose.
      APPEND ls_cand_pm TO lt_purpose_match.
    ENDLOOP.

    DATA lt_ranked TYPE zcl_ci_job_variant_repo=>ty_variant_t.
    lt_ranked = COND #( WHEN lt_purpose_match IS NOT INITIAL THEN lt_purpose_match ELSE lt_candidates ).

    SORT lt_ranked BY rank_weight DESCENDING.

    DATA(lv_top_weight) = lt_ranked[ 1 ]-rank_weight.

    DATA lt_top TYPE zcl_ci_job_variant_repo=>ty_variant_t.
    LOOP AT lt_ranked INTO DATA(ls_ranked) WHERE rank_weight = lv_top_weight.
      APPEND ls_ranked TO lt_top.
    ENDLOOP.

    IF lines( lt_top ) > 1.
      rs_result-recommended = pick_most_recently_run( lt_top ).
    ELSE.
      rs_result-recommended = lt_top[ 1 ].
    ENDIF.

    DATA lt_alt TYPE zcl_ci_job_variant_repo=>ty_variant_t.
    LOOP AT lt_candidates INTO DATA(ls_alt) WHERE variant_kk <> rs_result-recommended-variant_kk.
      APPEND ls_alt TO lt_alt.
    ENDLOOP.
    rs_result-alternatives = lt_alt.

    rs_result-explanation = build_explanation(
                               is_variant           = rs_result-recommended
                               iv_purpose_requested = lv_purpose
                               iv_ambiguous         = xsdbool( lines( lt_purpose_match ) > 1 ) ).

  ENDMETHOD.


  METHOD pick_most_recently_run.

    DATA lv_best_variant TYPE variant.
    DATA lv_best_ts      TYPE timestampl VALUE '00000000000000'.

    LOOP AT it_candidates INTO DATA(ls_cand).
      SELECT SINGLE MAX( created_at )
        FROM zci_job_aud
        WHERE variant_kk = @ls_cand-variant_kk
          AND result_status = 'SUCCESS'
        INTO @DATA(lv_ts).

      IF lv_ts > lv_best_ts.
        lv_best_ts      = lv_ts.
        lv_best_variant = ls_cand-variant_kk.
      ENDIF.
    ENDLOOP.

    IF lv_best_variant IS NOT INITIAL.
      READ TABLE it_candidates INTO rs_variant WITH KEY variant_kk = lv_best_variant.
    ENDIF.

    " No successful run history yet (or the winner is no longer in the list):
    " fall back to the first candidate. This must test rs_variant itself - the
    " aggregate SELECT above always leaves sy-subrc = 0 even when zci_job_aud
    " has no matching rows, so sy-subrc never signals "nothing picked" here.
    IF rs_variant IS INITIAL AND lines( it_candidates ) > 0.
      rs_variant = it_candidates[ 1 ].
    ENDIF.

  ENDMETHOD.


  METHOD build_explanation.

    IF iv_ambiguous = abap_true.
      rv_explanation = |Recommended { is_variant-display_name } ({ is_variant-variant_kk }): highest-ranked | &&
                       |{ iv_purpose_requested } variant for { is_variant-country_code }, AKTYP { is_variant-aktyp }. | &&
                       |Other matching variants were considered but ranked lower.|.
    ELSE.
      rv_explanation = |Recommended { is_variant-display_name } ({ is_variant-variant_kk }): active | &&
                       |{ iv_purpose_requested } variant for { is_variant-country_code }, AKTYP { is_variant-aktyp }.|.
    ENDIF.

  ENDMETHOD.

ENDCLASS.
