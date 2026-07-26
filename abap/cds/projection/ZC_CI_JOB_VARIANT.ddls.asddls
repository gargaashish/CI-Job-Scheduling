@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'CI Job Scheduling - Variants (consumption)'
@ObjectModel.semanticKey: ['Aktyp', 'VariantKk']
define root view entity ZC_CI_JOB_VARIANT
  provider contract transactional_query
  as projection on ZI_CI_JOB_VARIANT
{
  key Aktyp,
  key VariantKk,
      ObjectKk,
      DisplayName,
      CountryCode,
      CompanyCode,
      Purpose,
      ActiveFlag,
      AllowImmediate,
      AllowFuture,
      AllowSimulation,
      RiskLevel,
      RankWeight,
      Description
}
