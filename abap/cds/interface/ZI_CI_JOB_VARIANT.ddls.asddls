@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'CI Job Scheduling - Governed Variants'
define root view entity ZI_CI_JOB_VARIANT
  as select from zci_job_var
{
  key aktyp                          as Aktyp,
  key variant_kk                     as VariantKk,
      object_kk                      as ObjectKk,
      display_name                   as DisplayName,
      country_code                   as CountryCode,
      company_code                   as CompanyCode,
      purpose                        as Purpose,
      active_flag                    as ActiveFlag,
      allow_immediate                as AllowImmediate,
      allow_future                   as AllowFuture,
      allow_simulation               as AllowSimulation,
      risk_level                     as RiskLevel,
      rank_weight                    as RankWeight,
      description                    as Description
}
where active_flag = 'X'
