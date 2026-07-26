@EndUserText.label: 'CI Job Scheduling - Recommend action input'
define abstract entity ZCI_A_RECOMMEND_IN
{
  country_code  : abap.char(3);
  aktyp         : abap.char(4);
  purpose       : abap.char(10);
  exec_mode     : abap.char(10);
  schedule_date : abap.dats;
  schedule_time : abap.tims;
  dry_run       : abap_boolean;
  request_text  : abap.char(132);
}
