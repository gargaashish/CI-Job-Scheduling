@EndUserText.label: 'CI Job Scheduling - Recommend action result'
define abstract entity ZCI_A_RECOMMEND_RESULT
{
  token                 : sysuuid_x16;
  request_id            : abap.char(20);
  aktyp                 : abap.char(4);
  variant_kk            : abap.char(14);
  display_name          : abap.char(40);
  country_code          : abap.char(3);
  explanation           : abap.string(0);
  alternatives          : abap.string(0);
  resolved_schedule_ts  : timestampl;
  status                : abap.char(10);
  error_code            : abap.char(20);
  error_message         : abap.char(255);
}
