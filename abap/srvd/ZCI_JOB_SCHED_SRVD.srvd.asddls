@EndUserText.label: 'CI Job Scheduling - OData Service Definition'
define service ZCI_JOB_SCHED_SRVD {
  expose ZC_CI_JOB_VARIANT as Variants;
  expose ZC_CI_JOB_REQUEST as Requests;
}
