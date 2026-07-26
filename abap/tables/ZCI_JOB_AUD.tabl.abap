@EndUserText.label : 'CI Job Scheduling - Audit Log'
@AbapCatalog.enhancement.category : #NOT_EXTENSIBLE
@AbapCatalog.tableCategory : #TRANSPARENT
@AbapCatalog.deliveryClass : #A
define table zci_job_aud {
  key mandt         : mandt not null;
  key audit_id      : sysuuid_x16 not null;
  request_id        : abap.char(20);
  step              : abap.char(12);
  user_id           : syuname;
  aktyp             : aktyp_kk;
  variant_kk        : variant;
  request_text      : abap.char(132);
  intent_json       : abap.string(0);
  recommend_json    : abap.string(0);
  confirm_status    : abap.char(10);
  schedule_ts       : timestampl;
  exec_mode         : abap.char(10);
  result_status     : abap.char(10);
  sap_jobname       : btcjob;
  sap_jobcount      : btcjobcnt;
  p_runref          : abap.char(20);
  error_code        : abap.char(10);
  error_text        : abap.char(132);
  created_at        : timestampl;

}
