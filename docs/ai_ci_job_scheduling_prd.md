# PRD: AI-Assisted CI Job Scheduling on Top of RFKK_MA_SCHEDULER

## Document control

- Product name: AI-Assisted CI Job Scheduling
- Target landscape: SAP CI / FI-CA background scheduling using RFKK_MA_SCHEDULER
- Primary users: Country operations users, billing/invoicing controllers, CI support team, SAP operations team
- Technical consumers: Claude Code integrated with SAP, ABAP developers, integration developers, security team
- Objective: Enable business users to request country-specific CI job execution in natural language, receive an approved scheduler variant recommendation, confirm execution, and schedule the job immediately or for a future time.

## Product summary

The solution adds an AI-assisted orchestration layer on top of the existing RFKK_MA_SCHEDULER framework instead of replacing it. Existing scheduler variants remain the source of truth, while a conversational assistant or smart portal interprets user intent such as “run invoicing for SG now” or “schedule billing for Germany at 5 PM”, maps the request to approved variants, asks for user confirmation, and then triggers the job scheduling flow in SAP.[cite:40][cite:42][cite:52]

The product must support immediate execution, deferred scheduling, country-based authorization, recommendation of the best matching variant, and a full audit trail of request, recommendation, confirmation, and resulting job scheduling action. The preferred execution pattern is controlled event-based triggering or an approved job scheduling wrapper rather than direct free-text program execution.[cite:40][cite:47][cite:50]

## Problem statement

Current CI jobs are scheduled through RFKK_MA_SCHEDULER using predefined variants. Business users generally need technical knowledge of which variant to use and when to trigger it, while different countries complete validation at different times and want the flexibility to run their jobs only after validation is complete. This creates dependency on IT or expert users and increases the risk of selecting the wrong variant or starting the wrong process at the wrong time.

The business wants a simpler, more guided experience with an AI flavor. Users should be able to express intent in business language, receive a recommended scheduler variant, confirm it, and let the system schedule the job in a controlled way. The solution must preserve SAP governance, avoid uncontrolled batch execution, and remain aligned with standard background-event and application-job scheduling patterns.[cite:40][cite:41][cite:52]

## Goals

- Enable natural-language requests for CI billing, invoicing, reruns, retries, and related mass activity jobs.
- Reuse existing RFKK_MA_SCHEDULER variants as the governed execution catalog.
- Propose only approved variants; never allow the AI layer to invent programs, variants, or parameters.
- Support immediate execution and future scheduling, for example “schedule at 5 PM today”.
- Require explicit user confirmation before a scheduling action is executed.
- Provide country-aware authorization and filtering so users only see or execute variants allowed for their country or role.
- Record end-to-end audit history.
- Expose implementation-friendly services that Claude Code can build against in SAP.

## Non-goals

- Replacing RFKK_MA_SCHEDULER logic.
- Allowing arbitrary job submission from free text.
- Letting the AI modify variant contents directly.
- Bypassing SAP authorizations or operational approval controls.
- Solving mass-activity business validation itself; this product only supports execution after validation completion or after approval.

## Users and personas

### Country operations user

A billing or invoicing user responsible for one or more countries who wants to trigger approved CI jobs after country-level validation is complete. This user should not need technical knowledge of scheduler variants.

### CI support lead

A power user or support analyst who can view a broader set of variants, review run history, and handle ambiguous requests.

### SAP operations / basis

The team responsible for background processing standards, monitoring, batch windows, and production controls.

### Product / compliance stakeholders

Stakeholders who need auditable controls over who requested, confirmed, and scheduled each run.

## Scope

### In scope

- Conversational or portal-based request intake.
- Variant discovery and metadata retrieval from SAP.
- AI intent parsing and recommendation.
- Confirmation workflow.
- Scheduling for immediate or future execution.
- Event-based or job-wrapper-based SAP execution.
- Monitoring response payload with job identifiers.
- Audit log.
- Authorization filtering.
- Optional validation-status check before allowing scheduling.

### Out of scope for MVP

- Self-healing retry orchestration.
- Automatic dependency graph optimization across all countries.
- Autonomous execution with no confirmation.
- Variant creation or maintenance UI.
- Predictive capacity planning.

## Core product principles

1. Variants remain the source of truth.
2. AI recommends but does not directly decide execution without confirmation.
3. Execution is controlled by SAP services with explicit authorization checks.
4. All actions are auditable.
5. The user experience must feel simple and business-friendly even though the backend is governed and technical.

## End-to-end user journeys

### Journey 1: Immediate execution

1. User says: “Execute invoicing job of SG now.”
2. System parses intent as country = SG, process = invoicing, requested time = immediate.
3. System fetches eligible variants for SG and invoicing.
4. System ranks variants and proposes the most appropriate one.
5. User sees explanation, impact summary, and confirmation prompt.
6. User confirms.
7. System schedules the corresponding job immediately through the approved execution path.
8. System returns job name, job count, planned start time, and monitoring reference.

### Journey 2: Scheduled future execution

1. User says: “Schedule billing for Germany at 5 PM.”
2. System parses country = DE, process = billing, requested time = today 17:00 in configured user or country timezone.
3. System finds the matching eligible variant.
4. System asks for confirmation showing the variant and scheduled time.
5. User confirms.
6. System creates the scheduled job or event-linked job for 5 PM.
7. System returns the created schedule details.

### Journey 3: Ambiguous request

1. User says: “Run invoicing for SG.”
2. System finds multiple candidates, for example standard invoicing, retry invoicing, and delta invoicing.
3. System asks a clarifying question or shows a shortlist with recommendation.
4. User selects or confirms one option.
5. System proceeds to scheduling.

### Journey 4: Validation gate

1. User says: “Run billing for FR now.”
2. System checks optional validation status from an external or SAP business rule source.
3. If validation is incomplete, the assistant responds that the run is blocked and explains why.
4. If an override model exists, the assistant routes for approval instead of scheduling.

## Functional requirements

### FR-1 Natural language intake

The solution shall accept free-text requests such as:
- Run invoicing for SG
- Execute SG billing now
- Schedule Germany billing at 5 PM
- Show available billing variants for France
- Which invoicing run should I execute for Singapore today

The NLP layer shall detect at minimum:
- Country or country group
- Process type
- Execution timing, immediate or future
- Optional date
- Optional time
- Optional environment or purpose, such as rerun or retry

### FR-2 Variant catalog retrieval

The solution shall retrieve a governed list of available RFKK_MA_SCHEDULER variants and metadata needed for recommendation and execution.

Minimum metadata model:
- Variant ID / name
- Human-friendly display name
- Job type, for example billing or invoicing
- Country / market / legal entity mapping
- Active or inactive flag
- Environment, such as DEV / QA / PROD if relevant
- Description / business explanation
- Risk level
- Immediate execution allowed flag
- Future scheduling allowed flag
- Allowed roles / country authorization scope
- Optional dependency / predecessor rule
- Execution adapter type, for example EVENT or DIRECT_SCHEDULER
- Execution target details, such as event name or wrapper class / FM / report name
- Default timezone
- Recommended rank or scoring hints

### FR-3 Variant recommendation

The system shall propose one recommended variant or a ranked shortlist based on structured intent and metadata. Recommendation factors should include country, process type, variant status, usage purpose, user authorization, and optional business rules.

The assistant shall provide an explanation such as:
- “Recommended because this is the standard active SG invoicing variant.”
- “Retry variant not selected because your request did not mention retry processing.”

### FR-4 Confirmation workflow

Before any scheduling action is executed, the user shall explicitly confirm. Confirmation shall include:
- Variant name
- Country
- Process type
- Planned start date/time
- Execution mode, immediate or scheduled
- Summary of impact / notes

The system shall reject execution if confirmation is missing, expired, or no longer valid due to metadata changes.

### FR-5 Immediate scheduling

If the user requests immediate execution and confirms, the system shall trigger the approved scheduling path immediately.

### FR-6 Future scheduling

If the user requests a future time and confirms, the system shall support scheduling for the requested date/time. The assistant must normalize user phrasing such as “today 5 PM”, “tomorrow 8 AM”, or explicit local timestamps and store the resolved timestamp and timezone.

### FR-7 Authorization filtering

Users shall only be able to discover, confirm, and execute variants allowed for their country, role, and execution privileges.

### FR-8 Audit logging

The system shall persist at least:
- User request text
- Structured interpreted intent
- Returned candidate variants
- Recommended variant
- User confirmation details
- Final execution payload
- Result, including job name / count or failure details
- Timestamps
- User identity

### FR-9 Monitoring response

After scheduling, the system shall return structured monitoring data such as:
- Job name
- Job count
- Scheduled start date/time
- Current status
- Correlation / request ID
- Variant used

### FR-10 Explainability

The assistant shall explain the proposed action in business-friendly language, including why a variant was selected and any blockers.

### FR-11 Validation rules support

The design shall allow an optional pre-check service that determines whether the run can proceed based on validation completion or other business rules.

### FR-12 Failure handling

If scheduling fails, the assistant shall return a friendly error response and log the technical details for support. Examples include authorization failure, missing variant mapping, invalid date/time, event configuration missing, and scheduler wrapper error.

## Non-functional requirements

### NFR-1 Security

All services must require SAP authentication and authorization checks. Variant discovery, recommendation, and scheduling must be role-aware. Free-text input must never lead to unrestricted program execution.

### NFR-2 Performance

For normal catalog sizes, the assistant should return variant recommendations within a few seconds. Scheduling confirmation should return status quickly, even if downstream job execution is asynchronous.

### NFR-3 Reliability

The scheduling action must be idempotent within a configurable confirmation window to prevent accidental duplicate triggers from repeated clicks or chat retries.

### NFR-4 Auditability

Every decision and action must be traceable for operations and compliance review.

### NFR-5 Extensibility

The design must allow new countries, new CI processes, and new variants without changing the AI orchestration architecture.

### NFR-6 Timezone correctness

Future scheduling must use an explicit timezone strategy, such as user timezone, country default timezone, or plant / market timezone. The chosen strategy must be consistent and visible in confirmation.

## Product UX requirements

### Chat mode

The UI should support a conversational interaction, for example:

User: “Schedule invoicing for SG at 5 PM.”

Assistant:
- “I found 2 Singapore invoicing variants.”
- “Recommended: SG_INV_STANDARD.”
- “Reason: active standard production variant for SG invoicing.”
- “Planned start: 25-Jul-2026 17:00 SGT.”
- “Do you want to schedule this job?”

Buttons:
- Confirm
- Choose another variant
- Cancel

### Portal mode

A portal / Fiori app may complement chat mode with:
- Search box with AI intent parsing
- Variant cards / table
- Schedule time selector
- Confirmation dialog
- Recent runs
- Status view

## Detailed solution design

## Architecture overview

Recommended logical components:

1. Conversation UI or smart portal
2. AI intent parsing layer
3. SAP orchestration API layer
4. Variant metadata service
5. Recommendation engine
6. Confirmation token service
7. Scheduling execution service
8. Audit log service
9. Optional validation-status service

## Proposed SAP implementation components

### 1. Variant registry model

A governed registry must exist because RFKK_MA_SCHEDULER variants alone do not carry all business metadata needed for AI recommendation. Create a custom table or view layer to enrich scheduler variants.

Recommended custom table: `ZCI_JOB_VARIANT_REG`

Suggested fields:

| Field | Purpose |
|---|---|
| MANDT | Client |
| VARIANT_ID | Scheduler variant name |
| DISPLAY_NAME | Friendly label |
| JOB_TYPE | BILLING / INVOICING / RETRY / RERUN |
| COUNTRY_CODE | SG / DE / FR etc. |
| COMPANY_CODE | Optional company code |
| SUBAREA | Optional mass activity subarea |
| ACTIVE_FLAG | Variant active for use |
| EXEC_MODE | EVENT / DIRECT |
| EVENT_ID | Background event if event-based |
| WRAPPER_ID | Wrapper FM / class / report reference |
| TIMEZONE | Default timezone |
| ALLOW_IMMEDIATE | X / blank |
| ALLOW_FUTURE | X / blank |
| RISK_LEVEL | LOW / MED / HIGH |
| AUTH_GROUP | Authorization grouping |
| DESCRIPTION | Business explanation |
| VALIDATION_RULE_ID | Optional gate check |
| RANK_WEIGHT | Recommendation weight |
| LAST_CHANGED_BY | Governance |
| LAST_CHANGED_AT | Governance |

The product should use this table as the main catalog for AI discovery and execution eligibility.

### 2. Variant read service

Create an OData or REST-friendly SAP service that returns variants eligible for the current user and optionally filtered by country, process type, or free-text lookup.

Suggested service: `ZCI_JOB_VARIANT_SRV`

Suggested operations:
- `GET /variants`
- `GET /variants?country=SG&jobType=INVOICING`
- `GET /variants/{variantId}`
- `POST /variants/search-intent`

Recommended response fields:
- Variant ID
- Display name
- Country
- Job type
- Description
- Active flag
- Execution capabilities
- Recommended score inputs
- Timezone
- Authorization status
- Optional last run metadata

Implementation note:
- This service should join registry metadata with selected scheduler details and authorization checks.
- It should never expose variants outside the caller’s allowed scope.

### 3. Intent interpretation service

Claude Code can handle the LLM side, but SAP should expose a structured intent endpoint or contract so the orchestration stays deterministic.

Recommended intent schema:

```json
{
  "requestText": "schedule invoicing for SG at 5 PM",
  "countryCode": "SG",
  "jobType": "INVOICING",
  "requestedMode": "SCHEDULED",
  "requestedDate": "2026-07-25",
  "requestedTime": "17:00:00",
  "timezone": "Asia/Singapore",
  "purpose": "STANDARD",
  "confidence": 0.94
}
```

Claude can produce this structure, but SAP must validate each field before use.

### 4. Recommendation service

Create a server-side recommendation endpoint so recommendation logic remains auditable and not purely prompt-based.

Suggested service: `ZCI_JOB_RECOMMEND_SRV`

Endpoint:
- `POST /recommendation`

Input:
- Structured intent
- User context

Output:
- Recommended variant
- Ranked alternative variants
- Reason codes
- Any blockers
- Default scheduled time resolution

Suggested response:

```json
{
  "requestId": "REQ-20260725-0001",
  "recommendedVariant": {
    "variantId": "SG_INV_STANDARD",
    "displayName": "Singapore Standard Invoicing",
    "countryCode": "SG",
    "jobType": "INVOICING",
    "executionMode": "EVENT",
    "eventId": "Z_SG_INV"
  },
  "alternatives": [
    {
      "variantId": "SG_INV_RETRY",
      "reason": "Retry-specific variant"
    }
  ],
  "explanation": "Selected because this is the active standard invoicing variant for Singapore.",
  "blockers": []
}
```

### 5. Confirmation token service

A confirmation token prevents stale or tampered requests from being scheduled.

Suggested service: `ZCI_JOB_CONFIRM_SRV`

Flow:
- Assistant requests recommendation.
- SAP returns a `requestId` and `confirmationToken` tied to user, recommended variant, resolved schedule time, and expiry.
- User confirms.
- Scheduling service accepts only a valid unexpired token.

This avoids a frontend or chat client sending manipulated scheduling parameters after recommendation.

### 6. Scheduling execution service

Create a single governed SAP endpoint for actual scheduling.

Suggested service: `ZCI_JOB_EXECUTE_SRV`

Primary endpoint:
- `POST /schedule`

Input:
- Confirmation token
- Explicit user confirmation flag
- Optional selected alternative variant if user chose one from shortlist
- Requested execution time if editable within confirmation step

Output:
- Success / failure
- Job name
- Job count
- Scheduled timestamp
- Correlation ID
- Technical execution path used

Recommended payload:

```json
{
  "confirmationToken": "<token>",
  "confirmed": true,
  "selectedVariantId": "SG_INV_STANDARD",
  "scheduleTimestamp": "2026-07-25T17:00:00+08:00"
}
```

Response example:

```json
{
  "status": "SCHEDULED",
  "jobName": "ZCI_SG_INV_20260725_1700",
  "jobCount": "12345600",
  "scheduledAt": "2026-07-25T17:00:00+08:00",
  "variantId": "SG_INV_STANDARD",
  "requestId": "REQ-20260725-0001",
  "correlationId": "CORR-20260725-0001"
}
```

## Execution strategy options

### Option A: Event-based execution (recommended)

The recommended backend pattern is to map approved variants to background events and trigger the corresponding event after confirmation. SAP background processing supports event-triggered job starts, and ABAP can raise such events using `BP_EVENT_RAISE`.[cite:40][cite:47][cite:50]

Design pattern:
- Preconfigure jobs or scheduler logic to wait on specific events.
- Map each approved country/process variant to an event.
- On confirmation, raise the corresponding event immediately or at the scheduled time via a controlled wrapper.

Advantages:
- Decouples conversational UI from batch runtime.
- Keeps standard SAP background-event pattern.
- Easy to govern and monitor.
- Reduces risk of arbitrary job construction.

Implementation notes:
- If the request is for immediate execution, raise the event immediately.
- If the request is for future execution, create a background job or scheduler wrapper that will raise the event at the requested time.
- The event-raising wrapper must validate authorization and token data first.

Suggested ABAP wrapper responsibilities:
- Validate confirmation token
- Resolve variant metadata
- If immediate: call `BP_EVENT_RAISE`
- If future: create a background job that runs a small report/class at scheduled time and then calls `BP_EVENT_RAISE`
- Persist audit record

### Option B: Direct scheduler wrapper

If event-based mapping is not practical for all variants, create a wrapper class / FM that schedules the corresponding RFKK_MA_SCHEDULER execution path using the approved variant.

Advantages:
- More direct if the current landscape already centrally controls scheduler execution.

Disadvantages:
- Slightly tighter coupling to scheduler mechanics.
- More care needed for time-based and immediate paths.

Recommendation:
- Prefer Event mode where feasible.
- Allow Direct mode as a supported adapter type in the registry for exceptional cases.

## Proposed ABAP technical objects

These names are examples and can be adjusted to your naming standards.

### Database tables

- `ZCI_JOB_VARIANT_REG` — variant registry and metadata
- `ZCI_JOB_AUDIT` — request / recommendation / confirmation / scheduling audit
- `ZCI_JOB_CONF_TOK` — confirmation token store if token state is persisted server-side

### Classes

- `ZCL_CI_JOB_INTENT_VALIDATOR`
- `ZCL_CI_JOB_VARIANT_REPO`
- `ZCL_CI_JOB_RECOMMENDER`
- `ZCL_CI_JOB_CONFIRMATION`
- `ZCL_CI_JOB_SCHEDULER`
- `ZCL_CI_JOB_AUTH`
- `ZCL_CI_JOB_AUDIT`
- `ZCL_CI_JOB_TIME_RESOLVER`
- `ZCL_CI_JOB_VALIDATION_GATE`

### Function modules or RAP / OData actions

Possible service operations:
- `Z_CI_GET_VARIANTS`
- `Z_CI_RECOMMEND_VARIANT`
- `Z_CI_CONFIRM_REQUEST`
- `Z_CI_SCHEDULE_JOB`
- `Z_CI_GET_JOB_STATUS`

### Background reports / helper programs

- `ZCI_RAISE_EVENT_BG` — helper program scheduled for future time that raises the target event.
- `ZCI_JOB_STATUS_SYNC` — optional status synchronization if custom monitor is built.

## API contract detail

### API 1: Fetch eligible variants

Purpose: provide all eligible variants for current user and filters.

Request:

```json
{
  "countryCode": "SG",
  "jobType": "INVOICING",
  "activeOnly": true
}
```

Response:

```json
{
  "variants": [
    {
      "variantId": "SG_INV_STANDARD",
      "displayName": "Singapore Standard Invoicing",
      "countryCode": "SG",
      "jobType": "INVOICING",
      "description": "Standard production invoicing run for Singapore",
      "allowImmediate": true,
      "allowFuture": true,
      "executionMode": "EVENT",
      "timezone": "Asia/Singapore"
    }
  ]
}
```

### API 2: Recommend variant

Purpose: return best variant and alternatives.

Request:

```json
{
  "requestText": "Schedule invoicing for SG at 5 PM",
  "intent": {
    "countryCode": "SG",
    "jobType": "INVOICING",
    "requestedMode": "SCHEDULED",
    "requestedDate": "2026-07-25",
    "requestedTime": "17:00:00",
    "timezone": "Asia/Singapore",
    "purpose": "STANDARD"
  }
}
```

Response:

```json
{
  "requestId": "REQ-20260725-0001",
  "confirmationToken": "TOKEN-ABC",
  "recommendedVariant": {
    "variantId": "SG_INV_STANDARD",
    "displayName": "Singapore Standard Invoicing"
  },
  "alternatives": [
    {
      "variantId": "SG_INV_RETRY",
      "displayName": "Singapore Retry Invoicing",
      "reason": "Use only for retry processing"
    }
  ],
  "resolvedSchedule": {
    "mode": "SCHEDULED",
    "timestamp": "2026-07-25T17:00:00+08:00",
    "timezone": "Asia/Singapore"
  },
  "explanation": "Selected because this is the active standard invoicing variant for Singapore."
}
```

### API 3: Confirm and schedule

Purpose: schedule immediate or future execution.

Request:

```json
{
  "requestId": "REQ-20260725-0001",
  "confirmationToken": "TOKEN-ABC",
  "confirmed": true,
  "selectedVariantId": "SG_INV_STANDARD"
}
```

Response:

```json
{
  "status": "SCHEDULED",
  "jobName": "ZCI_SG_INV_20260725_1700",
  "jobCount": "12345600",
  "scheduledAt": "2026-07-25T17:00:00+08:00",
  "variantId": "SG_INV_STANDARD",
  "requestId": "REQ-20260725-0001"
}
```

### API 4: Get request / job status

Purpose: provide monitoring feedback to portal/chat.

Request:

```json
{
  "requestId": "REQ-20260725-0001"
}
```

Response:

```json
{
  "requestId": "REQ-20260725-0001",
  "variantId": "SG_INV_STANDARD",
  "jobName": "ZCI_SG_INV_20260725_1700",
  "jobCount": "12345600",
  "status": "RELEASED",
  "scheduledAt": "2026-07-25T17:00:00+08:00",
  "createdBy": "USER1"
}
```

## Recommendation logic

The recommendation engine should use deterministic matching rules first and AI only for interpretation and explanation.

Suggested ranking logic:
1. Authorization match mandatory
2. Active flag mandatory
3. Exact country match preferred over regional fallback
4. Exact job type match mandatory
5. Purpose match, such as standard vs retry
6. Validation rule pass if required
7. Higher rank weight preferred
8. If still tied, most recently used standard variant may be suggested

This prevents the LLM from becoming the final decision engine.

## Time handling design

Future scheduling is a key feature and needs explicit rules.

### Supported time expressions

- now
- today at 5 PM
- tomorrow 8 AM
- 25 Jul 2026 17:00
- next business day 9 AM, only if business-calendar logic is later added

### Time resolution rules

- If the user provides no timezone, use variant timezone or user default timezone based on configuration.
- The resolved time must always be shown in confirmation before scheduling.
- Past times must be rejected with a corrective prompt.
- A configurable minimum lead time may be enforced, for example 5 minutes from current time.

### Suggested SAP component

Create `ZCL_CI_JOB_TIME_RESOLVER` to validate and normalize timestamps before confirmation token creation.

## Security and authorization design

Authorization must be enforced in SAP, not only in Claude or the UI.

Recommended controls:
- Role-based access to countries and job types
- Separate privilege for immediate execution vs future scheduling
- Optional maker-checker approval for high-risk variants
- Token validation to prevent payload tampering
- Logging of all denied attempts

Possible authorization approach:
- Custom authorization object such as `Z_CI_JOB` with fields ACTVT, COUNTRY, JOBTYPE, RISKLVL
- Optional mapping from business roles to `AUTH_GROUP`

## Audit and logging design

Every important step must be written to `ZCI_JOB_AUDIT`.

Suggested fields:
- AUDIT_ID
- REQUEST_ID
- USER_ID
- REQUEST_TEXT
- INTENT_JSON
- RECOMMENDATION_JSON
- CONFIRMATION_STATUS
- SELECTED_VARIANT
- SCHEDULE_TIMESTAMP
- EXECUTION_MODE
- RESULT_STATUS
- JOB_NAME
- JOB_COUNT
- ERROR_CODE
- ERROR_TEXT
- CREATED_AT

## Integration with Claude Code

Claude Code can act as the orchestration client but should not directly schedule jobs without calling SAP APIs. The SAP backend must remain the enforcement point.

Recommended Claude responsibilities:
- Accept natural language from the user
- Convert it into structured intent
- Call SAP variant fetch / recommendation APIs
- Present response in conversational language
- Capture confirmation
- Call SAP schedule API
- Show resulting job details

Recommended SAP responsibilities:
- Validate intent fields
- Filter eligible variants by authorization
- Return recommendation and confirmation token
- Perform scheduling only after valid confirmation
- Persist audit records

## Suggested implementation plan

### Phase 1: Foundation

- Inventory current RFKK_MA_SCHEDULER variants
- Define metadata model
- Create variant registry table
- Populate and govern country/job mappings
- Define authorization design

### Phase 2: Core SAP services

- Build variant retrieval service
- Build recommendation service
- Build confirmation token mechanism
- Build schedule execution service
- Build audit logging
- Implement event-based wrapper and direct wrapper adapters

### Phase 3: Claude integration

- Define prompt / intent schema
- Integrate Claude with SAP service endpoints
- Implement chat confirmation flow
- Implement error and clarification patterns

### Phase 4: UX and monitoring

- Build Fiori / portal monitor if required
- Add recent runs and request history
- Add optional validation gate service

### Phase 5: Hardening

- Security testing
- Duplicate prevention testing
- Timezone testing
- Negative scenario testing
- Production support procedures

## MVP scope recommendation

For fastest delivery, the MVP should include:
- Billing and invoicing job types only
- Country-specific variant lookup
- Immediate and future scheduling
- Confirmation workflow
- Event-based execution wherever possible
- Audit log
- Basic status response

The MVP should defer:
- Multi-step approval chains
- AI-generated operational advice beyond variant recommendation
- Advanced dependency orchestration

## Detailed acceptance criteria

### Variant discovery
- Given an authorized SG user, when variants are requested for SG invoicing, only SG invoicing variants active for that user are returned.
- Given an unauthorized user, restricted variants are not returned.

### Recommendation
- Given “run invoicing for SG”, the system returns either one recommended SG invoicing variant or a shortlist with explanation.
- Given ambiguous input, the system asks a clarifying question or provides alternatives.

### Confirmation
- Given a recommendation, no scheduling occurs until explicit confirmation is received.
- Given an expired or invalid token, scheduling is blocked.

### Immediate execution
- Given confirmed immediate execution, the system schedules the job and returns job identifiers.

### Future execution
- Given confirmed future execution at 5 PM, the system schedules the run for the resolved 5 PM timestamp in the correct timezone.

### Security
- Given a user outside authorization scope, scheduling is rejected and logged.

### Audit
- Given any successful or failed request, an audit entry exists with request, decision, and result data.

## Error scenarios

The assistant and backend must handle at least these cases:
- No matching variant found
- Multiple variants found and no user choice yet
- User not authorized
- Requested time in the past
- Invalid time expression
- Variant inactive
- Validation gate failed
- Event mapping missing
- Scheduler wrapper failed
- Duplicate confirmation / retry submission

## Testing strategy

### Unit tests
- Intent field validation
- Ranking logic
- Time resolution
- Authorization checks
- Token validation

### Integration tests
- Variant lookup from registry
- Recommendation service
- Event raise flow
- Direct scheduling wrapper flow
- Audit persistence

### UAT scenarios
- “Run SG invoicing now”
- “Schedule DE billing at 5 PM”
- “Show variants for FR invoicing”
- Unauthorized country request
- Retry variant explicit request
- Past-time scheduling rejection

## Operational considerations

- Define support ownership for metadata maintenance.
- Define who can activate / deactivate variants in the registry.
- Define retention for audit logs.
- Define how scheduler / event configuration changes are synchronized with registry entries.
- Define fallback manual process if assistant or API is unavailable.

## Open design decisions

These decisions should be finalized before build starts:
- Whether the UI entry point is chat only, portal only, or both
- Whether to use RAP / OData / REST for the SAP APIs
- Whether all variants can be converted to event-based execution or a mixed adapter model is needed
- Which timezone policy becomes standard
- Whether validation completion is checked from SAP tables, a custom status table, or an external system
- Whether high-risk runs require additional approval

## Recommended final design decision

The recommended design is a mixed AI-plus-rule-based orchestration model. The AI layer should interpret user intent and explain options, while SAP-owned services handle variant retrieval, ranking, confirmation, authorization, and final scheduling. Existing RFKK_MA_SCHEDULER variants remain the governed execution foundation, and event-based triggering should be the preferred execution adapter because SAP supports background-event job triggering through `BP_EVENT_RAISE` and related background processing patterns.[cite:40][cite:47][cite:50]

This approach gives the client the AI-led user experience they want without compromising control, auditability, or operational safety. It also gives Claude Code a clear implementation contract: fetch eligible variants, request recommendation, present confirmation, and call SAP scheduling only through governed APIs.[cite:41][cite:42][cite:52]
