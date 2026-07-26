@EndUserText.label : 'CI Job Scheduling - Confirmation Tokens'
@AbapCatalog.enhancement.category : #NOT_EXTENSIBLE
@AbapCatalog.tableCategory : #TRANSPARENT
@AbapCatalog.deliveryClass : #A
define table zci_job_tok {
  key mandt         : mandt not null;
  key token         : sysuuid_x16 not null;
  request_id        : abap.char(20);
  user_id           : syuname;
  aktyp             : aktyp_kk;
  variant_kk        : variant;
  country_code      : land1;
  schedule_ts       : timestampl;
  exec_mode         : abap.char(10);
  dry_run           : abap.char(1);
  status            : abap.char(10);
  sap_jobname       : btcjob;
  sap_jobcount      : btcjobcnt;
  issued_at         : timestampl;
  expires_at        : timestampl;

}
