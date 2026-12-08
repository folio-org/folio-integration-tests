# mgr-tenant-entitlements integration tests

Karate tests for `mgr-tenant-entitlements` (and, for the platform application scenarios, `mgr-applications`).

## Platform applications and Kafka event dependencies (FAT-29088)

The platform application and event dependency scenarios are split in two groups.

### Shared-safe scenarios (`@SharedSafe`)

They are rejected or validate-only requests, or tenant-level changes on a tenant that the scenario creates and deletes.
They never entitle a platform application and never change a global setting, so they run on the shared snapshot
environments together with the rest of the module:

| Feature | Covers |
| ------- | ------ |
| `platform-application-validation` | regular app rejected by the platform endpoint, platform app rejected in tenant entitle and desired-state writes, duplicate and mixed requests, validate-only platform requests (MGRENTITLE-213, MGRENTITLE-214) |
| `event-dependency-validation` | matched events, missing optional producer, missing required producer with strict validation off / on (MGRENTITLE-215) |
| `application-without-events-regression` | applications without event declarations are still entitled, upgraded and revoked (FAT-29088 AC4) |
| `mgr-applications/platform-applications` | platform scope is persisted, several versions of a platform app, app-sidecar / app-mgr-services style descriptors (MGRAPPS-130, MGRAPPS-131, MGRAPPS-132) |

```
mvn test -DargLine="-Dkarate.env=snapshot" -pl common,testrail-integration,mgr-tenant-entitlements -Dtest=MgrTenantEntitlementsTests
```

### Isolated-environment scenarios (`@Isolated`)

A platform entitlement, upgrade or revocation applies to **every tenant of the deployment**, and the result of the
missing-required-producer scenarios depends on the global `strict-event-validation` setting. These scenarios must only
run on an **isolated environment** that no other test run uses at the same time:

| Feature | Covers |
| ------- | ------ |
| `platform-application-entitlement` | entitle, repeat, second version rejected, upgrade, lower version rejected, dependency order, a failed validation applies nothing, validate-only does not apply (MGRENTITLE-213, MGRENTITLE-214) |
| `platform-application-dependencies` | tenant application depending on a platform application (app-sidecar), platform application not listed in tenant entitlements, upgrades blocked by dependent tenant / platform applications (MGRENTITLE-211, MGRENTITLE-212, MGRENTITLE-213) |
| `platform-application-revocation` | successful revoke, revoke blocked by a dependent tenant / platform application, validate-only revoke, invalid application (MGRENTITLE-222) |
| `event-dependency-entitlement` | event matched by an entitled / platform producer, missing optional producer, missing required producer with strict validation off / on (MGRENTITLE-215) |
| `platform-joint-change` | joint platform and tenant change (MGRENTITLE-214), **disabled** until that story is published |

They are in `MgrTenantEntitlementsPlatformTests`, which is skipped unless `-Disolated.environment=true` is passed and
fails fast on the `snapshot` and `snapshot-2` environments.

### Environment configuration

The isolated environment must run `mgr-tenant-entitlements` with:

* **Event dependency validation enabled.** The root README says to set `VALIDATION_INTERFACE_INTEGRITY_ENABLED` to
  `false` in test environments. The isolated scenarios rely on the entitlement validators (dependency, interface
  integrity and event dependency validation) actually running, so they must **not** run on an environment configured
  that way: enable the validation before running them (verify the exact switch of the mgr-tenant-entitlements version
  under test).
* `STRICT_EVENT_VALIDATION` (property `application.validation.event-dependency.strict-event-validation`), `false` by
  default. Missing required producers only warn when it is `false` and fail the request when it is `true`.
  The tests cannot change it, so run the isolated tests once per setting and pass the same value to Maven:

```
# instance started with STRICT_EVENT_VALIDATION=false
mvn test -DargLine="-Dkarate.env=<isolated env> -Disolated.environment=true -DstrictEventValidation=false" -pl common,testrail-integration,mgr-tenant-entitlements -Dtest=MgrTenantEntitlementsPlatformTests,MgrTenantEntitlementsTests

# instance restarted with STRICT_EVENT_VALIDATION=true
mvn test -DargLine="-Dkarate.env=<isolated env> -Disolated.environment=true -DstrictEventValidation=true" -pl common,testrail-integration,mgr-tenant-entitlements -Dtest=MgrTenantEntitlementsPlatformTests,MgrTenantEntitlementsTests
```

`-DstrictEventValidation` defaults to `false`. On a shared environment the shared-safe `event-dependency-validation`
feature follows the same property, so pass the value that the shared instance really uses.

### Assumptions to confirm

The following contracts were not published when these tests were written and are isolated in one place each:

* Validate-only platform requests (dry-run) have no published contract yet (MGRENTITLE-214). The existing
  `POST /entitlements/validate` cannot be used, because it requires a `tenantId` and platform requests have none. The three
  scenarios that need it are tagged `@Ignore` (`platform-application-validation`, `platform-application-entitlement`,
  `platform-application-revocation`); the request is isolated in `@platformValidate` in `reusable/platform-helpers.feature`.
* A joint platform and tenant change is `PUT /entitlements/state` with an extra `platformApplications` array
  (`@jointState` in `reusable/platform-helpers.feature`); its feature is disabled.
* `DELETE /entitlements/platform` (MGRENTITLE-222) takes the same body as the entitle and upgrade requests. Revoke
  rejections are asserted by status only, because the messages are not documented yet. Rejected platform requests return a `service_error` whose details (for example `Application is not platform-scoped`) are in `errors[0].parameters`, so the tests match on the whole response text.
