@EndUserText.label : 'CI Job Scheduling - Variant Registry'
@AbapCatalog.enhancement.category : #NOT_EXTENSIBLE
@AbapCatalog.tableCategory : #TRANSPARENT
@AbapCatalog.deliveryClass : #A
define table zci_job_var {
  key mandt         : mandt not null;
  key aktyp         : aktyp_kk not null;
  key variant_kk    : variant not null;
  object_kk         : object_kk;
  display_name      : abap.char(40);
  country_code      : land1;
  company_code      : bukrs;
  purpose           : abap.char(10);
  active_flag       : abap.char(1);
  allow_immediate   : abap.char(1);
  allow_future      : abap.char(1);
  allow_simulation  : abap.char(1);
  risk_level        : abap.char(4);
  auth_group        : abap.char(10);
  valid_rule_id     : abap.char(20);
  rank_weight       : abap.int4;
  description       : abap.char(60);
  last_changed_by   : syuname;
  last_changed_at   : timestampl;

}
