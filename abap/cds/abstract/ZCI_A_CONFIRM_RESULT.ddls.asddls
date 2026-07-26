@EndUserText.label: 'CI Job Scheduling - ConfirmSchedule action result'
define abstract entity ZCI_A_CONFIRM_RESULT
{
  accepted : abap_boolean;
  status   : abap.char(10);
  reason   : abap.char(30);
}
