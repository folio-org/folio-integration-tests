@SharedSafe
Feature: platform application requests that are rejected or only validated

  # FAT-29088 / MGRENTITLE-213, MGRENTITLE-214, MGRENTITLE-222
  # Shared-safe: every request in this feature is rejected or validate-only, so no platform application is entitled
  # and no global setting changes. Applications and tenants use random names and are removed after each scenario.
  # The scenarios that really entitle platform applications are in the @Isolated features.

  Background:
    * url baseUrl
    * configure readTimeout = 3000000
    * def keycloakResponse = callonce read('classpath:common/eureka/keycloak.feature@getKeycloakMasterToken')
    * def masterToken = keycloakResponse.response.access_token
    * def helpers = 'classpath:eureka/mgr-tenant-entitlements/reusable/platform-helpers.feature'
    * def builders = call read('classpath:eureka/mgr-tenant-entitlements/reusable/builders.js')
    * def suffix = nowMillis() + '-' + uuid().substring(0, 4)

    * def createdAppIds = []
    * def platformEntitledIds = []
    * def createdTenantIds = []
    * def run =
      """
      function(tag, arg) {
        arg.masterToken = karate.get('masterToken');
        return karate.call(karate.get('helpers') + tag, arg);
      }
      """
    # registers an application and remembers it for cleanup; platform applications are also revoked on cleanup
    * def registerApp =
      """
      function(o) {
        var r = run('@registerApp', { descriptor: karate.get('builders').app(o) });
        karate.appendTo('createdAppIds', r.applicationId);
        if (o.scope == 'platform') {
          karate.appendTo('platformEntitledIds', r.applicationId);
        }
        return r.applicationId;
      }
      """
    * def createTenant =
      """
      function(prefix) {
        var id = uuid();
        karate.call('classpath:common/eureka/tenant.feature@create', { tenantId: id, tenantName: prefix + nowMillis() });
        karate.appendTo('createdTenantIds', id);
        return id;
      }
      """
    * configure afterScenario =
      """
      function() {
        run('@cleanup', {
          tenantIds: karate.get('createdTenantIds'),
          platformApplicationIds: karate.get('platformEntitledIds'),
          applicationIds: karate.get('createdAppIds')
        });
      }
      """

  @Negative
  @MGRENTITLE-213
  Scenario: a regular (tenant-scoped) application is rejected by the platform endpoint
    * def regularName = 'it-regular-' + suffix
    * def explicitName = 'it-explicit-' + suffix
    # one application has no scope at all, the other one has the explicit tenant scope
    * def regularId = registerApp({ name: regularName, version: '1.0.0' })
    * def explicitId = registerApp({ name: explicitName, version: '1.0.0', scope: 'tenant' })

    * def entitled = run('@platformPost', { applications: [regularId] })
    * match entitled.status == 400
    * match entitled.bodyText contains 'Application is not platform-scoped'

    * def entitledExplicit = run('@platformPost', { applications: [explicitId] })
    * match entitledExplicit.status == 400
    * match entitledExplicit.bodyText contains 'Application is not platform-scoped'

    * def upgraded = run('@platformPut', { applications: [regularId] })
    * match upgraded.status == 400

  @Negative
  @MGRENTITLE-213
  Scenario: a platform application is rejected in tenant entitle and in a desired-state write
    * def platformName = 'it-platform-' + suffix
    * def platformId = registerApp({ name: platformName, version: '1.0.0', scope: 'platform' })
    * def tenantId = createTenant('platrej')

    * def entitled = run('@tenantEntitleRaw', { tenantId: tenantId, applications: [platformId], async: false })
    * match entitled.status == 400
    * match entitled.bodyText contains 'Tenant request contains platform-scoped applications'
    * match entitled.bodyText contains platformId

    # the desired-state write is rejected the same way
    * def applied = run('@tenantStateRaw', { tenantId: tenantId, applications: [platformId], async: false })
    * match applied.status == 400
    * match applied.bodyText contains 'Tenant request contains platform-scoped applications'
    * match applied.bodyText contains platformId

    # nothing was stored for the tenant and the platform application has no tenant entitlement
    * def tenantEntitlements = run('@tenantEntitlements', { tenantId: tenantId })
    * match tenantEntitlements.applicationIds == []
    * def platformEntitlements = run('@applicationEntitlements', { applicationId: platformId })
    * match platformEntitlements.totalRecords == 0

  @Negative
  @MGRENTITLE-213
  Scenario: an invalid platform request is rejected as a whole
    * def platformId = registerApp({ name: 'it-platform-' + suffix, version: '1.0.0', scope: 'platform' })
    * def regularId = registerApp({ name: 'it-regular-' + suffix, version: '1.0.0' })

    # the same application twice
    * def duplicated = run('@platformPost', { applications: [platformId, platformId] })
    * match duplicated.status == 400
    * match duplicated.bodyText contains 'Request contains the same application more than once'

    # a valid platform application next to a regular one: the whole request is rejected
    * def mixed = run('@platformPost', { applications: [platformId, regularId] })
    * match mixed.status == 400
    * match mixed.bodyText contains 'Application is not platform-scoped'

  @Positive
  @Negative
  @MGRENTITLE-214
  @Ignore
  Scenario: validate-only requests accept a platform application and reject a regular one
    # DISABLED (@Ignore) until MGRENTITLE-214 publishes validate-only platform requests. POST /entitlements/validate cannot be
    # used: it requires a tenantId (400 "tenantId must not be null"), and platform requests have no tenant.
    # The steps use the assumed @platformValidate helper; adjust it when the real contract is known.
    * def platformId = registerApp({ name: 'it-platform-' + suffix, version: '1.0.0', scope: 'platform' })
    * def regularId = registerApp({ name: 'it-regular-' + suffix, version: '1.0.0' })

    * def validEntitle = run('@platformValidate', { type: 'platform_entitle', applications: [platformId] })
    * match validEntitle.status == 204

    * def invalidEntitle = run('@platformValidate', { type: 'platform_entitle', applications: [regularId] })
    * match invalidEntitle.status == 400
    * match invalidEntitle.bodyText contains 'Application is not platform-scoped'

    # validation never entitles anything, so a platform application stays without an entitlement
    * def platformEntitlements = run('@applicationEntitlements', { applicationId: platformId })
    * match platformEntitlements.totalRecords == 0
