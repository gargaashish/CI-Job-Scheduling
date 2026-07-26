@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'CI Job Scheduling - Requests (consumption)'
@ObjectModel.semanticKey: ['RequestId']
define root view entity ZC_CI_JOB_REQUEST
  provider contract transactional_query
  as projection on ZI_CI_JOB_REQUEST
{
  key Token,
      RequestId,
      Aktyp,
      VariantKk,
      CountryCode,
      ScheduleTs,
      ExecMode,
      DryRun,
      Status,
      SapJobname,
      SapJobcount,
      IssuedAt,
      ExpiresAt
}
