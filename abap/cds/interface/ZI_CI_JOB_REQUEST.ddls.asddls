@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'CI Job Scheduling - Request Lifecycle'
define root view entity ZI_CI_JOB_REQUEST
  as select from zci_job_tok
{
  key token                          as Token,
      request_id                     as RequestId,
      aktyp                          as Aktyp,
      variant_kk                     as VariantKk,
      country_code                   as CountryCode,
      schedule_ts                    as ScheduleTs,
      exec_mode                      as ExecMode,
      dry_run                        as DryRun,
      status                         as Status,
      sap_jobname                    as SapJobname,
      sap_jobcount                   as SapJobcount,
      issued_at                      as IssuedAt,
      expires_at                     as ExpiresAt
}
